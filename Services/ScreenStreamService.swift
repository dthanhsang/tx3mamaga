import Foundation
import UIKit
import AVFoundation
import CoreMedia
import VideoToolbox
import Combine
import Security

private final class AtomicStopFlag {
    private let lock = NSLock()
    private var value = false

    var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ newValue: Bool) {
        lock.lock()
        value = newValue
        lock.unlock()
    }
}

/// Bộ tách khung hình H.264 Annex-B chạy tách riêng trên serial DispatchQueue (tránh xung đột @MainActor).
private final class H264AnnexBParser {
    private let queue = DispatchQueue(label: "adbbox.h264.parser")
    private var annexBBuffer = Data()
    private var sps: Data?
    private var pps: Data?
    private var formatDescription: CMVideoFormatDescription?
    private var frameCountWindow = 0
    private var totalBytes = 0
    private var gotSPS = false
    private var gotPPS = false
    private var consumedDummyByte = false
    private var expectDummyByte = true
    private var lastFPSDate = Date()
    private var lastStatsDate = Date()

    var onSampleBuffer: ((CMSampleBuffer, Int?) -> Void)?
    var onStats: ((Int, Bool, Bool) -> Void)?

    func reset(expectDummyByte: Bool = true) {
        queue.async { [weak self] in
            guard let self else { return }
            self.annexBBuffer.removeAll(keepingCapacity: false)
            self.sps = nil
            self.pps = nil
            self.formatDescription = nil
            self.frameCountWindow = 0
            self.totalBytes = 0
            self.gotSPS = false
            self.gotPPS = false
            self.expectDummyByte = expectDummyByte
            self.consumedDummyByte = !expectDummyByte
            self.lastFPSDate = Date()
            self.lastStatsDate = Date()
        }
    }

    func append(_ chunk: Data) {
        queue.async { [weak self] in
            guard let self, !chunk.isEmpty else { return }
            var data = chunk
            if self.expectDummyByte && !self.consumedDummyByte {
                // scrcpy với tunnel_forward=true + send_dummy_byte=true gửi đúng 1 byte 0x00 mở đầu
                if data.first == 0x00 {
                    data = Data(data.dropFirst(1))
                }
                self.consumedDummyByte = true
                if data.isEmpty { return }
            }

            self.totalBytes += data.count
            self.annexBBuffer.append(data)
            self.drainBuffer()

            let now = Date()
            if now.timeIntervalSince(self.lastStatsDate) >= 0.4 {
                self.lastStatsDate = now
                self.onStats?(self.totalBytes, self.gotSPS, self.gotPPS)
            }
        }
    }

    private func drainBuffer() {
        let bytes = [UInt8](annexBBuffer)
        let count = bytes.count
        guard count > 4 else { return }

        var startOffsets: [(offset: Int, startCodeLen: Int)] = []
        var i = 0
        while i + 3 < count {
            if bytes[i] == 0 && bytes[i + 1] == 0 {
                if bytes[i + 2] == 1 {
                    startOffsets.append((i, 3))
                    i += 3
                    continue
                } else if i + 3 < count && bytes[i + 2] == 0 && bytes[i + 3] == 1 {
                    startOffsets.append((i, 4))
                    i += 4
                    continue
                }
            }
            i += 1
        }

        guard startOffsets.count >= 2 else {
            if count > 2_000_000 {
                annexBBuffer.removeAll(keepingCapacity: false)
            }
            return
        }

        for idx in 0..<(startOffsets.count - 1) {
            let nalStart = startOffsets[idx].offset + startOffsets[idx].startCodeLen
            let nalEnd = startOffsets[idx + 1].offset
            guard nalEnd > nalStart else { continue }
            let nal = Data(bytes[nalStart..<nalEnd])
            handleNALUnit(nal)
        }

        let keepFrom = startOffsets.last!.offset
        annexBBuffer = Data(bytes[keepFrom..<count])
    }

    private func handleNALUnit(_ nal: Data) {
        guard let first = nal.first else { return }
        let nalType = first & 0x1F

        switch nalType {
        case 7: // SPS
            sps = nal
            gotSPS = true
            rebuildFormatDescriptionIfReady()
        case 8: // PPS
            pps = nal
            gotPPS = true
            rebuildFormatDescriptionIfReady()
        case 1, 5: // P-frame / IDR keyframe
            enqueueVideoFrame(nal)
        default:
            break
        }
    }

    private func rebuildFormatDescriptionIfReady() {
        guard let sps, let pps else { return }
        let spsBytes = [UInt8](sps)
        let ppsBytes = [UInt8](pps)

        var newDesc: CMVideoFormatDescription?
        let status = spsBytes.withUnsafeBufferPointer { spsBuf in
            ppsBytes.withUnsafeBufferPointer { ppsBuf in
                guard let spsBase = spsBuf.baseAddress, let ppsBase = ppsBuf.baseAddress else {
                    return OSStatus(-1)
                }
                let pointers: [UnsafePointer<UInt8>] = [spsBase, ppsBase]
                let sizes: [Int] = [spsBytes.count, ppsBytes.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault,
                    parameterSetCount: 2,
                    parameterSetPointers: pointers,
                    parameterSetSizes: sizes,
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &newDesc
                )
            }
        }
        if status == noErr, let desc = newDesc {
            formatDescription = desc
        }
    }

    private func enqueueVideoFrame(_ nal: Data) {
        guard let formatDescription else { return }

        var avccLength = UInt32(nal.count).bigEndian
        var avccData = Data(capacity: 4 + nal.count)
        withUnsafeBytes(of: &avccLength) { avccData.append(contentsOf: $0) }
        avccData.append(nal)

        let dataLen = avccData.count
        var blockBuffer: CMBlockBuffer?
        let bbStatus = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: dataLen,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: dataLen,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard bbStatus == kCMBlockBufferNoErr, let block = blockBuffer else { return }

        let copyStatus = avccData.withUnsafeBytes { rawBuf -> OSStatus in
            guard let base = rawBuf.baseAddress else { return OSStatus(-1) }
            return CMBlockBufferReplaceDataBytes(
                with: base,
                blockBuffer: block,
                offsetIntoDestination: 0,
                dataLength: dataLen
            )
        }
        guard copyStatus == kCMBlockBufferNoErr else { return }

        var sampleBuffer: CMSampleBuffer?
        var sizeArray = [dataLen]
        let sbStatus = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: block,
            formatDescription: formatDescription,
            sampleCount: 1,
            sampleTimingEntryCount: 0,
            sampleTimingArray: nil,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sizeArray,
            sampleBufferOut: &sampleBuffer
        )
        guard sbStatus == noErr, let sbuf = sampleBuffer else { return }

        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sbuf, createIfNecessary: true) {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dict,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }

        frameCountWindow += 1
        let elapsed = Date().timeIntervalSince(lastFPSDate)
        var measuredFPS: Int?
        if elapsed >= 1.0 {
            measuredFPS = Int(round(Double(frameCountWindow) / elapsed))
            frameCountWindow = 0
            lastFPSDate = Date()
        }

        onSampleBuffer?(sbuf, measuredFPS)
    }
}

/// Điều khiển trực tiếp màn hình Android Box bằng **scrcpy-server v5.1 chính chủ** (chạy tốt từ Android 5.0 đến Android 16,
/// gồm cả Amlogic TX3mini Android 7.1) trên **1 kết nối TCP ADB duy nhất** (đa luồng `sync:`, `shell:`, `localabstract:scrcpy`).
@MainActor
final class ScreenStreamService: ObservableObject {
    @Published private(set) var isStreaming = false
    @Published private(set) var isConnecting = false
    @Published private(set) var hasVideoFrame = false
    @Published private(set) var statusMessage = "Chưa kết nối"
    @Published private(set) var diagnosticText = ""
    @Published private(set) var fps: Int = 0
    @Published private(set) var receivedKB: Int = 0
    @Published private(set) var deviceSize: CGSize = CGSize(width: 1280, height: 720)
    @Published private(set) var errorMessage: String?

    let displayLayer = AVSampleBufferDisplayLayer()

    private static let scrcpyVersion = "5.1"
    private static let scrcpyRemotePath = "/data/local/tmp/scrcpy-server.jar"
    private static let scrcpyDownloadURL = URL(string: "https://github.com/Genymobile/scrcpy/releases/download/v5.1/scrcpy-server-v5.1")!

    private let keyStore = ADBKeyStore()
    private let parser = H264AnnexBParser()
    private var adbClient: DirectADBClient?
    private var closeServerChannel: (() -> Void)?
    private var closeVideoChannel: (() -> Void)?
    private var streamTask: Task<Void, Never>?
    private var controlQueue: [String] = []
    private var isFlushingControl = false
    private let stopFlag = AtomicStopFlag()

    init() {
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor

        parser.onSampleBuffer = { [weak self] sbuf, measuredFPS in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.displayLayer.status == .failed {
                    self.displayLayer.flush()
                }
                self.displayLayer.enqueue(sbuf)
                if !self.hasVideoFrame {
                    self.hasVideoFrame = true
                    self.isConnecting = false
                    self.isStreaming = true
                    self.statusMessage = "scrcpy trực tiếp"
                }
                if let measuredFPS {
                    self.fps = measuredFPS
                }
            }
        }

        parser.onStats = { [weak self] bytes, gotSPS, gotPPS in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.receivedKB = bytes / 1024
                if !self.hasVideoFrame {
                    self.diagnosticText = "Đã nhận \(self.receivedKB) KB · SPS:\(gotSPS ? "OK" : "…") PPS:\(gotPPS ? "OK" : "…")"
                }
            }
        }
    }

    func start(box: AndroidBox) {
        stop()
        stopFlag.set(false)
        isConnecting = true
        isStreaming = false
        hasVideoFrame = false
        errorMessage = nil
        receivedKB = 0
        statusMessage = "Đang khởi động scrcpy \(Self.scrcpyVersion)…"
        diagnosticText = "Chuẩn bị scrcpy-server.jar…"
        parser.reset(expectDummyByte: true)

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                // 1. Nạp scrcpy-server.jar (ưu tiên file nhúng sẵn trong app -> Documents -> tải từ GitHub nếu có mạng)
                let serverData = try await self.loadScrcpyServerData()
                if self.stopFlag.isStopped { return }

                // 2. Mở 1 kết nối TCP ADB DUY NHẤT (đa luồng) — tránh treo Android 7.1 Amlogic
                self.statusMessage = "Đang kết nối ADB tới \(box.host)…"
                self.diagnosticText = "Mở 1 kết nối TCP đa luồng…"
                let keyPair = try self.keyStore.loadOrCreate()
                let client = DirectADBClient(
                    host: box.host,
                    port: box.port,
                    privateKey: keyPair.privateKey,
                    publicKey: keyPair.publicKey
                )
                try await client.connect(timeout: 20)
                if self.stopFlag.isStopped {
                    client.close()
                    return
                }
                self.adbClient = client

                // 3. Lấy độ phân giải thật của Box
                if let sizeOut = try? await client.executeShell("wm size", timeout: 5),
                   let parsed = Self.parseWMSize(sizeOut) {
                    self.deviceSize = parsed
                }

                // 4. Đẩy scrcpy-server.jar lên Box nếu chưa có hoặc khác dung lượng
                let existingSizeText = (try? await client.executeShell("wc -c < \(Self.scrcpyRemotePath) 2>/dev/null || echo 0", timeout: 5)) ?? "0"
                let existingSize = Int(existingSizeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                if existingSize != serverData.count {
                    self.statusMessage = "Đang đẩy scrcpy-server lên Box…"
                    self.diagnosticText = "adb push \(serverData.count / 1024) KB…"
                    try await client.pushFile(data: serverData, remotePath: Self.scrcpyRemotePath)
                } else {
                    self.diagnosticText = "scrcpy-server đã sẵn sàng trên Box"
                }
                if self.stopFlag.isStopped { return }

                // 5. Dọn phiên scrcpy cũ (nếu có) và khởi chạy scrcpy-server v5.1
                _ = try? await client.executeShell("pkill -f com.genymobile.scrcpy.Server 2>/dev/null || true", timeout: 4)
                try? await Task.sleep(nanoseconds: 120_000_000)

                let launchCmd = "shell:CLASSPATH=\(Self.scrcpyRemotePath) app_process / com.genymobile.scrcpy.Server \(Self.scrcpyVersion) tunnel_forward=true audio=false control=false video_codec=h264 max_size=1280 video_bit_rate=2500000 max_fps=30 send_device_meta=false send_codec_meta=false send_frame_meta=false send_dummy_byte=true cleanup=true"

                self.statusMessage = "Đang chạy scrcpy-server trên Box…"
                self.diagnosticText = "Khởi chạy app_process scrcpy \(Self.scrcpyVersion)…"

                self.closeServerChannel = try await client.openStreamingChannel(
                    destination: launchCmd,
                    timeout: 10,
                    onData: { [weak self] chunk in
                        if let text = String(data: chunk, encoding: .utf8)?
                            .trimmingCharacters(in: .whitespacesAndNewlines),
                           !text.isEmpty {
                            DispatchQueue.main.async {
                                guard let self, !self.hasVideoFrame else { return }
                                self.diagnosticText = text
                            }
                        }
                    }
                )

                // 6. Chờ và mở socket `localabstract:scrcpy` ngay trên CÙNG kết nối TCP
                let h264Parser = self.parser
                var openedVideo = false
                for attempt in 1...40 {
                    if self.stopFlag.isStopped { return }
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    do {
                        self.closeVideoChannel = try await client.openStreamingChannel(
                            destination: "localabstract:scrcpy",
                            timeout: 3,
                            onData: { chunk in
                                h264Parser.append(chunk)
                            },
                            onClose: { [weak self] in
                                DispatchQueue.main.async {
                                    guard let self, !self.stopFlag.isStopped else { return }
                                    self.statusMessage = "Luồng hình ảnh đã ngắt"
                                    self.isStreaming = false
                                }
                            }
                        )
                        openedVideo = true
                        self.isStreaming = true
                        self.statusMessage = "Đã nối scrcpy, chờ khung hình…"
                        break
                    } catch {
                        if attempt % 4 == 0 && !self.hasVideoFrame {
                            self.diagnosticText = "Đang chờ scrcpy-server mở socket (\(attempt)/40)…"
                        }
                    }
                }

                if !openedVideo && !self.stopFlag.isStopped {
                    let detail = self.diagnosticText.isEmpty ? "Không mở được socket localabstract:scrcpy trên Box." : self.diagnosticText
                    throw NSError(domain: "ADBBOX.scrcpy", code: -2, userInfo: [NSLocalizedDescriptionKey: detail])
                }
            } catch {
                if !self.stopFlag.isStopped {
                    self.isConnecting = false
                    self.isStreaming = false
                    self.errorMessage = error.localizedDescription
                    self.statusMessage = "Không kết nối được scrcpy"
                }
            }
        }
    }

    func stop() {
        stopFlag.set(true)
        streamTask?.cancel()
        streamTask = nil
        closeVideoChannel?()
        closeVideoChannel = nil
        closeServerChannel?()
        closeServerChannel = nil
        adbClient?.close()
        adbClient = nil
        controlQueue.removeAll()
        isFlushingControl = false
        isStreaming = false
        isConnecting = false
        hasVideoFrame = false
        fps = 0
        receivedKB = 0
        parser.reset(expectDummyByte: true)
        displayLayer.flushAndRemoveImage()
        statusMessage = "Đã thoát điều khiển"
    }

    // MARK: - Nạp scrcpy-server.jar

    private func loadScrcpyServerData() async throws -> Data {
        // 1. Ưu tiên file scrcpy-server.jar đã được Codemagic tải và nhúng sẵn vào app
        if let bundleURL = Bundle.main.url(forResource: "scrcpy-server", withExtension: "jar"),
           let data = try? Data(contentsOf: bundleURL),
           data.count > 100_000 {
            return data
        }

        // 2. Bộ nhớ đệm trên iPhone
        let cacheURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("scrcpy-server-\(Self.scrcpyVersion).jar")
        if let cacheURL,
           let data = try? Data(contentsOf: cacheURL),
           data.count > 100_000 {
            return data
        }

        // 3. Tự tải từ GitHub chính chủ nếu iPhone có Internet (4G/Wi-Fi)
        diagnosticText = "Đang tải scrcpy-server v\(Self.scrcpyVersion) (717 KB)…"
        let (downloaded, response) = try await URLSession.shared.data(from: Self.scrcpyDownloadURL)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), downloaded.count > 100_000 else {
            throw NSError(
                domain: "ADBBOX.scrcpy",
                code: -3,
                userInfo: [NSLocalizedDescriptionKey: "Chưa có scrcpy-server.jar trong app và không tải được từ GitHub. Hãy build lại qua Codemagic hoặc bật 4G/Internet 1 lần để app tải 717 KB."]
            )
        }
        if let cacheURL {
            try? downloaded.write(to: cacheURL, options: .atomic)
        }
        return downloaded
    }

    // MARK: - Điều khiển cảm ứng & phím (chạy đa luồng trên CÙNG 1 kết nối TCP)

    func sendTap(normalized point: CGPoint) {
        let x = max(0, min(Int(deviceSize.width) - 1, Int(point.x * deviceSize.width)))
        let y = max(0, min(Int(deviceSize.height) - 1, Int(point.y * deviceSize.height)))
        enqueueControl("input tap \(x) \(y)")
    }

    func sendSwipe(from start: CGPoint, to end: CGPoint, durationMs: Int = 220) {
        let x1 = max(0, min(Int(deviceSize.width) - 1, Int(start.x * deviceSize.width)))
        let y1 = max(0, min(Int(deviceSize.height) - 1, Int(start.y * deviceSize.height)))
        let x2 = max(0, min(Int(deviceSize.width) - 1, Int(end.x * deviceSize.width)))
        let y2 = max(0, min(Int(deviceSize.height) - 1, Int(end.y * deviceSize.height)))
        let dur = max(80, min(1200, durationMs))
        enqueueControl("input swipe \(x1) \(y1) \(x2) \(y2) \(dur)")
    }

    func sendKey(_ keyCode: Int) {
        enqueueControl("input keyevent \(keyCode)")
    }

    func sendText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { return }
        let escaped = trimmed
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: " ", with: "%s")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "&", with: "\\&")
        enqueueControl("input text \"\(escaped)\"")
    }

    private func enqueueControl(_ command: String) {
        if controlQueue.count > 12 {
            controlQueue.removeFirst(controlQueue.count - 12)
        }
        controlQueue.append(command)
        guard !isFlushingControl else { return }
        isFlushingControl = true

        Task { [weak self] in
            guard let self else { return }
            defer { self.isFlushingControl = false }
            while !self.stopFlag.isStopped, !self.controlQueue.isEmpty {
                let cmd = self.controlQueue.removeFirst()
                if let client = self.adbClient, client.isConnected {
                    _ = try? await client.executeShell(cmd, timeout: 4)
                }
            }
        }
    }

    private static func parseWMSize(_ output: String) -> CGSize? {
        let lines = output.components(separatedBy: .newlines)
        for prefix in ["Override size:", "Physical size:"] {
            if let line = lines.first(where: { $0.contains(prefix) }) {
                let raw = line.replacingOccurrences(of: prefix, with: "").trimmingCharacters(in: .whitespaces)
                let parts = raw.split(separator: "x")
                if parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]), w > 0, h > 0 {
                    return CGSize(width: w, height: h)
                }
            }
        }
        return nil
    }
}
