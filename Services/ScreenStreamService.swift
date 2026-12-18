import Foundation
import UIKit
import AVFoundation
import CoreMedia
import VideoToolbox
import Combine
import Security

enum ScrcpyQualityPreset: String, CaseIterable, Identifiable {
    case smooth60 = "60 FPS"
    case hd60 = "720p 60"
    case saver = "Tiết kiệm"

    var id: String { rawValue }

    var maxSize: Int {
        switch self {
        case .smooth60: return 1024
        case .hd60: return 1280
        case .saver: return 854
        }
    }

    var bitRate: Int {
        switch self {
        case .smooth60: return 4_000_000
        case .hd60: return 6_000_000
        case .saver: return 2_000_000
        }
    }

    var maxFPS: Int {
        switch self {
        case .smooth60, .hd60: return 60
        case .saver: return 30
        }
    }
}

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

/// Bộ tách khung hình H.264 Annex-B tối ưu cho 60 FPS:
/// - Quét start-code trực tiếp bằng `withUnsafeBytes` (không copy toàn bộ buffer sang `[UInt8]`)
/// - Đẩy `CMSampleBuffer` thẳng vào `AVSampleBufferDisplayLayer` trên queue `.userInteractive`
private final class H264AnnexBParser {
    private let queue = DispatchQueue(label: "adbbox.h264.parser", qos: .userInteractive)
    private var annexBBuffer = Data()
    private var sps: Data?
    private var pps: Data?
    private var formatDescription: CMVideoFormatDescription?
    private var frameCountWindow = 0
    private var totalBytes = 0
    private var gotSPS = false
    private var gotPPS = false
    private var consumedDummyByte = false
    private var reportedFirstFrame = false
    private var lastFPSDate = Date()
    private var lastStatsDate = Date()
    private let displayLayer: AVSampleBufferDisplayLayer

    var onFirstFrame: (() -> Void)?
    var onFPSUpdate: ((Int) -> Void)?
    var onStats: ((Int, Bool, Bool) -> Void)?

    init(displayLayer: AVSampleBufferDisplayLayer) {
        self.displayLayer = displayLayer
    }

    func reset() {
        queue.async { [weak self] in
            guard let self else { return }
            self.annexBBuffer.removeAll(keepingCapacity: true)
            self.sps = nil
            self.pps = nil
            self.formatDescription = nil
            self.frameCountWindow = 0
            self.totalBytes = 0
            self.gotSPS = false
            self.gotPPS = false
            self.consumedDummyByte = false
            self.reportedFirstFrame = false
            self.lastFPSDate = Date()
            self.lastStatsDate = Date()
        }
    }

    func append(_ chunk: Data) {
        queue.async { [weak self] in
            guard let self, !chunk.isEmpty else { return }
            if !self.consumedDummyByte {
                self.consumedDummyByte = true
                if chunk.first == 0x00 {
                    if chunk.count == 1 { return }
                    self.annexBBuffer.append(chunk.dropFirst(1))
                } else {
                    self.annexBBuffer.append(chunk)
                }
            } else {
                self.annexBBuffer.append(chunk)
            }

            self.totalBytes += chunk.count
            self.drainBuffer()

            if !self.reportedFirstFrame {
                let now = Date()
                if now.timeIntervalSince(self.lastStatsDate) >= 0.4 {
                    self.lastStatsDate = now
                    self.onStats?(self.totalBytes, self.gotSPS, self.gotPPS)
                }
            }
        }
    }

    private func drainBuffer() {
        let count = annexBBuffer.count
        guard count > 4 else { return }

        var ranges: [(start: Int, end: Int)] = []
        var lastStart = -1
        var lastStartCodeLen = 0

        annexBBuffer.withUnsafeBytes { raw in
            guard let ptr = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            var i = 0
            while i + 3 < count {
                if ptr[i] == 0 && ptr[i + 1] == 0 {
                    if ptr[i + 2] == 1 {
                        if lastStart >= 0 {
                            ranges.append((lastStart + lastStartCodeLen, i))
                        }
                        lastStart = i
                        lastStartCodeLen = 3
                        i += 3
                        continue
                    } else if ptr[i + 2] == 0 && ptr[i + 3] == 1 {
                        if lastStart >= 0 {
                            ranges.append((lastStart + lastStartCodeLen, i))
                        }
                        lastStart = i
                        lastStartCodeLen = 4
                        i += 4
                        continue
                    }
                }
                i += 1
            }
        }

        guard !ranges.isEmpty, lastStart >= 0 else {
            if count > 2_000_000 {
                annexBBuffer.removeAll(keepingCapacity: true)
            }
            return
        }

        for r in ranges where r.end > r.start {
            let nal = annexBBuffer.subdata(in: r.start..<r.end)
            handleNALUnit(nal)
        }

        annexBBuffer = annexBBuffer.subdata(in: lastStart..<count)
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
        var newDesc: CMVideoFormatDescription?
        let status = sps.withUnsafeBytes { spsRaw -> OSStatus in
            guard let spsBase = spsRaw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return pps.withUnsafeBytes { ppsRaw -> OSStatus in
                guard let ppsBase = ppsRaw.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                let pointers: [UnsafePointer<UInt8>] = [spsBase, ppsBase]
                let sizes: [Int] = [sps.count, pps.count]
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

        let totalLen = 4 + nal.count
        var blockBuffer: CMBlockBuffer?
        let bbStatus = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: totalLen,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: totalLen,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard bbStatus == kCMBlockBufferNoErr, let block = blockBuffer else { return }

        var avccLength = UInt32(nal.count).bigEndian
        let lenStatus = withUnsafeBytes(of: &avccLength) { rawLen -> OSStatus in
            guard let base = rawLen.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: 0, dataLength: 4)
        }
        guard lenStatus == kCMBlockBufferNoErr else { return }

        let payStatus = nal.withUnsafeBytes { rawNal -> OSStatus in
            guard let base = rawNal.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: 4, dataLength: nal.count)
        }
        guard payStatus == kCMBlockBufferNoErr else { return }

        var sampleBuffer: CMSampleBuffer?
        var sizeArray = [totalLen]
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

        // Enqueue trực tiếp trên thread giải mã để đạt độ trễ thấp nhất & ổn định 60 FPS
        if displayLayer.status == .failed {
            displayLayer.flush()
        }
        displayLayer.enqueue(sbuf)

        if !reportedFirstFrame {
            reportedFirstFrame = true
            onFirstFrame?()
        }

        frameCountWindow += 1
        let now = Date()
        let elapsed = now.timeIntervalSince(lastFPSDate)
        if elapsed >= 1.0 {
            let measured = Int(round(Double(frameCountWindow) / elapsed))
            frameCountWindow = 0
            lastFPSDate = now
            onFPSUpdate?(measured)
        }
    }
}

/// Điều khiển trực tiếp Android Box bằng **scrcpy-server v5.1** ưu tiên **60 FPS** trên 1 kết nối TCP ADB duy nhất (TCP_NODELAY)
/// kèm kênh `shell:` tương tác giữ mở sẵn để thao tác chạm/vuốt phản hồi tức thì.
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
    @Published var quality: ScrcpyQualityPreset = .smooth60

    let displayLayer = AVSampleBufferDisplayLayer()

    private static let scrcpyVersion = "5.1"
    private static let scrcpyRemotePath = "/data/local/tmp/scrcpy-server.jar"
    private static let scrcpyDownloadURL = URL(string: "https://github.com/Genymobile/scrcpy/releases/download/v5.1/scrcpy-server-v5.1")!

    private let keyStore = ADBKeyStore()
    private let parser: H264AnnexBParser
    private var adbClient: DirectADBClient?
    private var closeServerChannel: (() -> Void)?
    private var closeVideoChannel: (() -> Void)?
    private var writeControlShell: ((Data) -> Void)?
    private var closeControlShell: (() -> Void)?
    private var streamTask: Task<Void, Never>?
    private let stopFlag = AtomicStopFlag()

    init() {
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
        parser = H264AnnexBParser(displayLayer: displayLayer)

        parser.onFirstFrame = { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.hasVideoFrame = true
                self.isConnecting = false
                self.isStreaming = true
                self.statusMessage = "scrcpy \(self.quality.rawValue)"
            }
        }

        parser.onFPSUpdate = { [weak self] measured in
            DispatchQueue.main.async { [weak self] in
                self?.fps = measured
            }
        }

        parser.onStats = { [weak self] bytes, gotSPS, gotPPS in
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.hasVideoFrame else { return }
                self.receivedKB = bytes / 1024
                self.diagnosticText = "Đã nhận \(self.receivedKB) KB · SPS:\(gotSPS ? "OK" : "…") PPS:\(gotPPS ? "OK" : "…")"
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
        let preset = quality
        statusMessage = "Đang khởi động scrcpy \(preset.rawValue)…"
        diagnosticText = "Chuẩn bị scrcpy-server.jar…"
        parser.reset()

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                let serverData = try await self.loadScrcpyServerData()
                if self.stopFlag.isStopped { return }

                self.statusMessage = "Đang kết nối ADB tới \(box.host)…"
                self.diagnosticText = "Mở kết nối TCP_NODELAY…"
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

                if let sizeOut = try? await client.executeShell("wm size", timeout: 5),
                   let parsed = Self.parseWMSize(sizeOut) {
                    self.deviceSize = parsed
                }

                let existingSizeText = (try? await client.executeShell("wc -c < \(Self.scrcpyRemotePath) 2>/dev/null || echo 0", timeout: 5)) ?? "0"
                let existingSize = Int(existingSizeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                if existingSize != serverData.count {
                    self.statusMessage = "Đang đẩy scrcpy-server lên Box…"
                    self.diagnosticText = "adb push \(serverData.count / 1024) KB…"
                    try await client.pushFile(data: serverData, remotePath: Self.scrcpyRemotePath)
                }
                if self.stopFlag.isStopped { return }

                // Mở sẵn 1 shell tương tác để gửi lệnh chạm/vuốt/phím tức thì (không spawn sh mỗi lần chạm!)
                if let ctrl = try? await client.writeChannelData(destination: "shell:", timeout: 6) {
                    self.writeControlShell = ctrl.write
                    self.closeControlShell = ctrl.close
                }

                _ = try? await client.executeShell("pkill -f com.genymobile.scrcpy.Server 2>/dev/null || true", timeout: 4)
                try? await Task.sleep(nanoseconds: 100_000_000)

                // Tối ưu 60 FPS + giảm độ trễ i-frame cho LAN
                let launchCmd = "shell:CLASSPATH=\(Self.scrcpyRemotePath) app_process / com.genymobile.scrcpy.Server \(Self.scrcpyVersion) tunnel_forward=true audio=false control=false video_codec=h264 max_size=\(preset.maxSize) video_bit_rate=\(preset.bitRate) max_fps=\(preset.maxFPS) video_codec_options=i-frame-interval=1 send_device_meta=false send_codec_meta=false send_frame_meta=false send_dummy_byte=true cleanup=true"

                self.statusMessage = "Đang chạy scrcpy \(preset.rawValue)…"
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

                let h264Parser = self.parser
                var openedVideo = false
                for attempt in 1...40 {
                    if self.stopFlag.isStopped { return }
                    try? await Task.sleep(nanoseconds: 200_000_000)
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
                        if attempt % 5 == 0 && !self.hasVideoFrame {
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

    func switchQuality(_ preset: ScrcpyQualityPreset, box: AndroidBox) {
        guard quality != preset else { return }
        quality = preset
        start(box: box)
    }

    func stop() {
        stopFlag.set(true)
        streamTask?.cancel()
        streamTask = nil
        closeVideoChannel?()
        closeVideoChannel = nil
        closeServerChannel?()
        closeServerChannel = nil
        closeControlShell?()
        closeControlShell = nil
        writeControlShell = nil
        adbClient?.close()
        adbClient = nil
        isStreaming = false
        isConnecting = false
        hasVideoFrame = false
        fps = 0
        receivedKB = 0
        parser.reset()
        displayLayer.flushAndRemoveImage()
        statusMessage = "Đã thoát điều khiển"
    }

    // MARK: - Nạp scrcpy-server.jar

    private func loadScrcpyServerData() async throws -> Data {
        if let bundleURL = Bundle.main.url(forResource: "scrcpy-server", withExtension: "jar"),
           let data = try? Data(contentsOf: bundleURL),
           data.count > 100_000 {
            return data
        }

        let cacheURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("scrcpy-server-\(Self.scrcpyVersion).jar")
        if let cacheURL,
           let data = try? Data(contentsOf: cacheURL),
           data.count > 100_000 {
            return data
        }

        diagnosticText = "Đang tải scrcpy-server v\(Self.scrcpyVersion) (717 KB)…"
        let (downloaded, response) = try await URLSession.shared.data(from: Self.scrcpyDownloadURL)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), downloaded.count > 100_000 else {
            throw NSError(
                domain: "ADBBOX.scrcpy",
                code: -3,
                userInfo: [NSLocalizedDescriptionKey: "Chưa có scrcpy-server.jar trong app và không tải được từ GitHub."]
            )
        }
        if let cacheURL {
            try? downloaded.write(to: cacheURL, options: .atomic)
        }
        return downloaded
    }

    // MARK: - Điều khiển tức thì qua shell tương tác giữ mở sẵn

    func sendTap(normalized point: CGPoint) {
        let x = max(0, min(Int(deviceSize.width) - 1, Int(point.x * deviceSize.width)))
        let y = max(0, min(Int(deviceSize.height) - 1, Int(point.y * deviceSize.height)))
        sendInstantCommand("input tap \(x) \(y)")
    }

    func sendSwipe(from start: CGPoint, to end: CGPoint, durationMs: Int = 180) {
        let x1 = max(0, min(Int(deviceSize.width) - 1, Int(start.x * deviceSize.width)))
        let y1 = max(0, min(Int(deviceSize.height) - 1, Int(start.y * deviceSize.height)))
        let x2 = max(0, min(Int(deviceSize.width) - 1, Int(end.x * deviceSize.width)))
        let y2 = max(0, min(Int(deviceSize.height) - 1, Int(end.y * deviceSize.height)))
        let dur = max(60, min(1000, durationMs))
        sendInstantCommand("input swipe \(x1) \(y1) \(x2) \(y2) \(dur)")
    }

    func sendKey(_ keyCode: Int) {
        sendInstantCommand("input keyevent \(keyCode)")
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
        sendInstantCommand("input text \"\(escaped)\"")
    }

    private func sendInstantCommand(_ cmd: String) {
        if let write = writeControlShell {
            write(Data((cmd + "\n").utf8))
            return
        }
        guard let client = adbClient, client.isConnected else { return }
        Task {
            _ = try? await client.executeShell(cmd, timeout: 3)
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
