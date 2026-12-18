import Foundation
import UIKit
import AVFoundation
import CoreMedia
import VideoToolbox
import Combine
import Security

enum ScrcpyQualityPreset: String, CaseIterable, Identifiable {
    case ultraSmooth = "Mượt 800p"
    case balanced = "Cân bằng 1024p"
    case hd = "Nét 720p"

    var id: String { rawValue }

    var maxSize: Int {
        switch self {
        case .ultraSmooth: return 800
        case .balanced: return 1024
        case .hd: return 1280
        }
    }

    var bitRate: Int {
        switch self {
        case .ultraSmooth: return 3_000_000
        case .balanced: return 4_000_000
        case .hd: return 5_500_000
        }
    }

    var maxFPS: Int { 60 }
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

/// Bộ giải mã luồng `scrcpy` sử dụng **`send_frame_meta=true`** (header chính xác 12 byte: 8B PTS/flags + 4B length)
/// giúp loại bỏ hoàn toàn chi phí quét Annex-B trên từng byte và đẩy thẳng khung hình lên `AVSampleBufferDisplayLayer`.
private final class ScrcpyFrameDecoder {
    private let queue = DispatchQueue(label: "adbbox.scrcpy.decoder", qos: .userInteractive)
    private var buffer = Data()
    private var sps: Data?
    private var pps: Data?
    private var formatDescription: CMVideoFormatDescription?
    private var consumedDummyByte = false
    private var reportedFirstFrame = false
    private var totalBytes = 0
    private var frameCountWindow = 0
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
            self.buffer.removeAll(keepingCapacity: true)
            self.sps = nil
            self.pps = nil
            self.formatDescription = nil
            self.consumedDummyByte = false
            self.reportedFirstFrame = false
            self.totalBytes = 0
            self.frameCountWindow = 0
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
                    self.buffer.append(chunk.dropFirst(1))
                } else {
                    self.buffer.append(chunk)
                }
            } else {
                self.buffer.append(chunk)
            }

            self.totalBytes += chunk.count
            self.drainFrames()

            if !self.reportedFirstFrame {
                let now = Date()
                if now.timeIntervalSince(self.lastStatsDate) >= 0.4 {
                    self.lastStatsDate = now
                    self.onStats?(self.totalBytes, self.sps != nil, self.pps != nil)
                }
            }
        }
    }

    private func drainFrames() {
        while buffer.count >= 12 {
            let base = buffer.startIndex
            let ptsAndFlags = buffer.readBE64(at: 0)
            let packetSize = Int(buffer.readBE32(at: 8))
            guard packetSize > 0, packetSize < 8 * 1024 * 1024 else {
                buffer.removeAll(keepingCapacity: false)
                return
            }
            guard buffer.count >= 12 + packetSize else { return }

            let payload = Data(buffer[(base + 12)..<(base + 12 + packetSize)])
            buffer.removeFirst(12 + packetSize)
            if buffer.isEmpty {
                buffer = Data()
            }

            let isConfig = (ptsAndFlags & (1 << 63)) != 0
            if isConfig {
                parseConfigNALs(payload)
            } else {
                decodeAccessUnit(payload)
            }
        }
    }

    private func parseConfigNALs(_ data: Data) {
        for nal in splitAnnexB(data) {
            guard let first = nal.first else { continue }
            let nalType = first & 0x1F
            if nalType == 7 {
                sps = nal
            } else if nalType == 8 {
                pps = nal
            }
        }
        rebuildFormatDescriptionIfReady()
    }

    private func decodeAccessUnit(_ data: Data) {
        let nals = splitAnnexB(data)
        guard !nals.isEmpty else { return }

        var frameNALs: [Data] = []
        for nal in nals {
            guard let first = nal.first else { continue }
            let nalType = first & 0x1F
            if nalType == 7 {
                sps = nal
                rebuildFormatDescriptionIfReady()
            } else if nalType == 8 {
                pps = nal
                rebuildFormatDescriptionIfReady()
            } else if nalType == 1 || nalType == 5 {
                frameNALs.append(nal)
            }
        }

        guard let formatDescription, !frameNALs.isEmpty else { return }

        let totalLen = frameNALs.reduce(0) { $0 + 4 + $1.count }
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

        var offset = 0
        for nal in frameNALs {
            var avccLen = UInt32(nal.count).bigEndian
            let s1 = withUnsafeBytes(of: &avccLen) { raw -> OSStatus in
                guard let base = raw.baseAddress else { return -1 }
                return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: offset, dataLength: 4)
            }
            guard s1 == kCMBlockBufferNoErr else { return }
            offset += 4

            let s2 = nal.withUnsafeBytes { raw -> OSStatus in
                guard let base = raw.baseAddress else { return -1 }
                return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: block, offsetIntoDestination: offset, dataLength: nal.count)
            }
            guard s2 == kCMBlockBufferNoErr else { return }
            offset += nal.count
        }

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

    private func splitAnnexB(_ data: Data) -> [Data] {
        let count = data.count
        guard count > 3 else { return [] }
        var ranges: [(Int, Int)] = []
        var lastStart = -1
        var lastLen = 0

        data.withUnsafeBytes { raw in
            guard let ptr = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            var i = 0
            while i + 3 < count {
                if ptr[i] == 0 && ptr[i + 1] == 0 {
                    if ptr[i + 2] == 1 {
                        if lastStart >= 0 { ranges.append((lastStart + lastLen, i)) }
                        lastStart = i; lastLen = 3; i += 3; continue
                    } else if ptr[i + 2] == 0 && ptr[i + 3] == 1 {
                        if lastStart >= 0 { ranges.append((lastStart + lastLen, i)) }
                        lastStart = i; lastLen = 4; i += 4; continue
                    }
                }
                i += 1
            }
        }

        if lastStart >= 0 && lastStart + lastLen < count {
            ranges.append((lastStart + lastLen, count))
        }
        return ranges.compactMap { $0.1 > $0.0 ? data.subdata(in: $0.0..<$0.1) : nil }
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
}

/// Điều khiển trực tiếp Android Box bằng **scrcpy v5.1 gốc**:
/// - `send_frame_meta=true` (header chính xác 12B, không quét thừa)
/// - Bỏ `i-frame-interval=1` (chuyển sang `i-frame-interval=10` để chip Amlogic chạy mượt tối đa)
/// - **Kênh điều khiển nhị phân gốc `control=true`** (`TYPE_INJECT_TOUCH_EVENT` / `TYPE_INJECT_KEYCODE` / `TYPE_INJECT_TEXT`)
///   gửi thẳng vào tiến trình Java scrcpy — độ trễ gần như 0 ms!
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
    @Published var quality: ScrcpyQualityPreset = .ultraSmooth

    let displayLayer = AVSampleBufferDisplayLayer()

    private static let scrcpyVersion = "5.1"
    private static let scrcpyRemotePath = "/data/local/tmp/scrcpy-server.jar"
    private static let scrcpyDownloadURL = URL(string: "https://github.com/Genymobile/scrcpy/releases/download/v5.1/scrcpy-server-v5.1")!

    private let keyStore = ADBKeyStore()
    private let decoder: ScrcpyFrameDecoder
    private var adbClient: DirectADBClient?
    private var closeServerChannel: (() -> Void)?
    private var closeVideoChannel: (() -> Void)?
    private var writeBinaryControl: ((Data) -> Void)?
    private var closeBinaryControl: (() -> Void)?
    private var streamTask: Task<Void, Never>?
    private let stopFlag = AtomicStopFlag()

    init() {
        displayLayer.videoGravity = .resizeAspect
        displayLayer.backgroundColor = UIColor.black.cgColor
        decoder = ScrcpyFrameDecoder(displayLayer: displayLayer)

        decoder.onFirstFrame = { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.hasVideoFrame = true
                self.isConnecting = false
                self.isStreaming = true
                self.statusMessage = "scrcpy · \(self.quality.rawValue)"
            }
        }

        decoder.onFPSUpdate = { [weak self] measured in
            DispatchQueue.main.async { [weak self] in
                self?.fps = measured
            }
        }

        decoder.onStats = { [weak self] bytes, gotSPS, gotPPS in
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
        statusMessage = "Đang khởi động scrcpy (\(preset.rawValue))…"
        diagnosticText = "Chuẩn bị scrcpy-server.jar…"
        decoder.reset()

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                let serverData = try await self.loadScrcpyServerData()
                if self.stopFlag.isStopped { return }

                self.statusMessage = "Đang kết nối ADB tới \(box.host)…"
                let keyPair = try self.keyStore.loadOrCreate()
                let client = DirectADBClient(
                    host: box.host,
                    port: box.port,
                    privateKey: keyPair.privateKey,
                    publicKey: keyPair.publicKey
                )
                try await client.connect(timeout: 20)
                if self.stopFlag.isStopped { client.close(); return }
                self.adbClient = client

                if let sizeOut = try? await client.executeShell("wm size", timeout: 5),
                   let parsed = Self.parseWMSize(sizeOut) {
                    self.deviceSize = parsed
                }

                let existingSizeText = (try? await client.executeShell("wc -c < \(Self.scrcpyRemotePath) 2>/dev/null || echo 0", timeout: 5)) ?? "0"
                let existingSize = Int(existingSizeText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                if existingSize != serverData.count {
                    self.statusMessage = "Đang đẩy scrcpy-server lên Box…"
                    try await client.pushFile(data: serverData, remotePath: Self.scrcpyRemotePath)
                }
                if self.stopFlag.isStopped { return }

                _ = try? await client.executeShell("pkill -f com.genymobile.scrcpy.Server 2>/dev/null || true", timeout: 4)
                try? await Task.sleep(nanoseconds: 100_000_000)

                // Bật control=true (điều khiển nhị phân tốc độ cao), send_frame_meta=true (header 12B chính xác), bỏ i-frame-interval=1
                let launchCmd = "shell:CLASSPATH=\(Self.scrcpyRemotePath) app_process / com.genymobile.scrcpy.Server \(Self.scrcpyVersion) tunnel_forward=true audio=false control=true video_codec=h264 max_size=\(preset.maxSize) video_bit_rate=\(preset.bitRate) max_fps=\(preset.maxFPS) video_codec_options=i-frame-interval=10 send_device_meta=false send_codec_meta=false send_frame_meta=true send_dummy_byte=true cleanup=true"

                self.statusMessage = "Đang chạy scrcpy-server…"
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

                // 1. Kết nối socket video đầu tiên: localabstract:scrcpy
                let frameDecoder = self.decoder
                var openedVideo = false
                for attempt in 1...40 {
                    if self.stopFlag.isStopped { return }
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    do {
                        self.closeVideoChannel = try await client.openStreamingChannel(
                            destination: "localabstract:scrcpy",
                            timeout: 3,
                            onData: { chunk in
                                frameDecoder.append(chunk)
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
                        break
                    } catch {
                        if attempt % 5 == 0 && !self.hasVideoFrame {
                            self.diagnosticText = "Đang chờ scrcpy-server mở socket (\(attempt)/40)…"
                        }
                    }
                }

                if !openedVideo {
                    throw NSError(domain: "ADBBOX.scrcpy", code: -2, userInfo: [NSLocalizedDescriptionKey: self.diagnosticText.isEmpty ? "Không mở được socket video scrcpy." : self.diagnosticText])
                }

                // 2. Kết nối socket điều khiển nhị phân thứ 2: localabstract:scrcpy (phản hồi tức thì ~0 ms)
                if let ctrl = try? await client.writeChannelData(destination: "localabstract:scrcpy", timeout: 5) {
                    self.writeBinaryControl = ctrl.write
                    self.closeBinaryControl = ctrl.close
                }

                self.isStreaming = true
                self.statusMessage = "Đã nối scrcpy, chờ khung hình…"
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
        closeBinaryControl?()
        closeBinaryControl = nil
        writeBinaryControl = nil
        closeVideoChannel?()
        closeVideoChannel = nil
        closeServerChannel?()
        closeServerChannel = nil
        adbClient?.close()
        adbClient = nil
        isStreaming = false
        isConnecting = false
        hasVideoFrame = false
        fps = 0
        receivedKB = 0
        decoder.reset()
        displayLayer.flushAndRemoveImage()
        statusMessage = "Đã thoát điều khiển"
    }

    private func loadScrcpyServerData() async throws -> Data {
        if let bundleURL = Bundle.main.url(forResource: "scrcpy-server", withExtension: "jar"),
           let data = try? Data(contentsOf: bundleURL),
           data.count > 100_000 {
            return data
        }
        let cacheURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("scrcpy-server-\(Self.scrcpyVersion).jar")
        if let cacheURL, let data = try? Data(contentsOf: cacheURL), data.count > 100_000 {
            return data
        }
        let (downloaded, response) = try await URLSession.shared.data(from: Self.scrcpyDownloadURL)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), downloaded.count > 100_000 else {
            throw NSError(domain: "ADBBOX.scrcpy", code: -3, userInfo: [NSLocalizedDescriptionKey: "Chưa có scrcpy-server.jar và không tải được từ GitHub."])
        }
        if let cacheURL { try? downloaded.write(to: cacheURL, options: .atomic) }
        return downloaded
    }

    // MARK: - Giao thức điều khiển nhị phân chính thức của scrcpy (độ trễ gần 0 ms)

    func sendTap(normalized point: CGPoint) {
        let w = max(1, Int(deviceSize.width))
        let h = max(1, Int(deviceSize.height))
        let x = max(0, min(w - 1, Int(point.x * CGFloat(w))))
        let y = max(0, min(h - 1, Int(point.y * CGFloat(h))))

        if let write = writeBinaryControl {
            write(Self.encodeTouchPacket(action: 0, x: x, y: y, screenW: w, screenH: h, pressure: 0xFFFF, buttons: 1))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
                self?.writeBinaryControl?(Self.encodeTouchPacket(action: 1, x: x, y: y, screenW: w, screenH: h, pressure: 0, buttons: 0))
            }
            return
        }
        fallbackShell("input tap \(x) \(y)")
    }

    func sendSwipe(from start: CGPoint, to end: CGPoint, durationMs: Int = 180) {
        let w = max(1, Int(deviceSize.width))
        let h = max(1, Int(deviceSize.height))
        let x1 = max(0, min(w - 1, Int(start.x * CGFloat(w))))
        let y1 = max(0, min(h - 1, Int(start.y * CGFloat(h))))
        let x2 = max(0, min(w - 1, Int(end.x * CGFloat(w))))
        let y2 = max(0, min(h - 1, Int(end.y * CGFloat(h))))

        if let write = writeBinaryControl {
            let steps = 8
            let stepDelay = Double(durationMs) / 1000.0 / Double(steps)
            write(Self.encodeTouchPacket(action: 0, x: x1, y: y1, screenW: w, screenH: h, pressure: 0xFFFF, buttons: 1))
            for i in 1...steps {
                let t = Double(i) / Double(steps)
                let cx = Int(Double(x1) + Double(x2 - x1) * t)
                let cy = Int(Double(y1) + Double(y2 - y1) * t)
                DispatchQueue.main.asyncAfter(deadline: .now() + stepDelay * Double(i)) { [weak self] in
                    self?.writeBinaryControl?(Self.encodeTouchPacket(action: 2, x: cx, y: cy, screenW: w, screenH: h, pressure: 0xFFFF, buttons: 1))
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + stepDelay * Double(steps + 1)) { [weak self] in
                self?.writeBinaryControl?(Self.encodeTouchPacket(action: 1, x: x2, y: y2, screenW: w, screenH: h, pressure: 0, buttons: 0))
            }
            return
        }
        fallbackShell("input swipe \(x1) \(y1) \(x2) \(y2) \(durationMs)")
    }

    func sendKey(_ keyCode: Int) {
        if let write = writeBinaryControl {
            write(Self.encodeKeyPacket(action: 0, keyCode: UInt32(keyCode)))
            write(Self.encodeKeyPacket(action: 1, keyCode: UInt32(keyCode)))
            return
        }
        fallbackShell("input keyevent \(keyCode)")
    }

    func sendText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { return }
        if let write = writeBinaryControl {
            let utf8 = Data(trimmed.utf8)
            var pkt = Data(capacity: 5 + utf8.count)
            pkt.append(1) // TYPE_INJECT_TEXT
            pkt.appendBE32(UInt32(utf8.count))
            pkt.append(utf8)
            write(pkt)
            return
        }
        let escaped = trimmed
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: " ", with: "%s")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "&", with: "\\&")
        fallbackShell("input text \"\(escaped)\"")
    }

    private func fallbackShell(_ cmd: String) {
        guard let client = adbClient, client.isConnected else { return }
        Task { _ = try? await client.executeShell(cmd, timeout: 3) }
    }

    private static func encodeKeyPacket(action: UInt8, keyCode: UInt32) -> Data {
        var data = Data(capacity: 14)
        data.append(0) // TYPE_INJECT_KEYCODE
        data.append(action)
        data.appendBE32(keyCode)
        data.appendBE32(0) // repeat
        data.appendBE32(0) // metaState
        return data
    }

    private static func encodeTouchPacket(action: UInt8, x: Int, y: Int, screenW: Int, screenH: Int, pressure: UInt16, buttons: UInt32) -> Data {
        var data = Data(capacity: 32)
        data.append(2) // TYPE_INJECT_TOUCH_EVENT
        data.append(action)
        data.appendBE64(UInt64(bitPattern: -2)) // POINTER_ID_GENERIC_FINGER
        data.appendBE32(UInt32(bitPattern: Int32(x)))
        data.appendBE32(UInt32(bitPattern: Int32(y)))
        data.appendBE16(UInt16(clamping: screenW))
        data.appendBE16(UInt16(clamping: screenH))
        data.appendBE16(pressure)
        data.appendBE32(1) // actionButton
        data.appendBE32(buttons)
        return data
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

private extension Data {
    mutating func appendBE16(_ v: UInt16) {
        var be = v.bigEndian
        Swift.withUnsafeBytes(of: &be) { append(contentsOf: $0) }
    }
    mutating func appendBE32(_ v: UInt32) {
        var be = v.bigEndian
        Swift.withUnsafeBytes(of: &be) { append(contentsOf: $0) }
    }
    mutating func appendBE64(_ v: UInt64) {
        var be = v.bigEndian
        Swift.withUnsafeBytes(of: &be) { append(contentsOf: $0) }
    }
    func readBE32(at offset: Int) -> UInt32 {
        var v: UInt32 = 0
        let start = startIndex + offset
        _ = Swift.withUnsafeMutableBytes(of: &v) { copyBytes(to: $0, from: start..<(start + 4)) }
        return UInt32(bigEndian: v)
    }
    func readBE64(at offset: Int) -> UInt64 {
        var v: UInt64 = 0
        let start = startIndex + offset
        _ = Swift.withUnsafeMutableBytes(of: &v) { copyBytes(to: $0, from: start..<(start + 8)) }
        return UInt64(bigEndian: v)
    }
}
