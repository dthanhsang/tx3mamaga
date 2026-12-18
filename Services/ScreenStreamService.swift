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
    private var lastFPSDate = Date()
    private var lastStatsDate = Date()
    private var sampleTextPreview: String = ""

    var onSampleBuffer: ((CMSampleBuffer, Int?) -> Void)?
    var onStats: ((Int, Bool, Bool, String) -> Void)?

    func reset() {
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
            self.sampleTextPreview = ""
            self.lastFPSDate = Date()
            self.lastStatsDate = Date()
        }
    }

    func append(_ chunk: Data) {
        queue.async { [weak self] in
            guard let self else { return }
            self.totalBytes += chunk.count
            if self.sampleTextPreview.isEmpty && !self.gotSPS && chunk.count > 0 {
                // Nếu Box trả về chuỗi lỗi văn bản (không có start code H.264) thì lưu lại để hiển thị chẩn đoán
                let head = chunk.prefix(120)
                if let text = String(data: head, encoding: .utf8),
                   text.contains("not found") || text.contains("ERROR") || text.contains("unable") || text.contains("permission") || text.contains("Usage:") {
                    self.sampleTextPreview = text.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            self.annexBBuffer.append(chunk)
            self.drainBuffer()

            let now = Date()
            if now.timeIntervalSince(self.lastStatsDate) >= 0.4 {
                self.lastStatsDate = now
                self.onStats?(self.totalBytes, self.gotSPS, self.gotPPS, self.sampleTextPreview)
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
                } else if bytes[i + 2] == 0 && bytes[i + 3] == 1 {
                    startOffsets.append((i, 4))
                    i += 4
                    continue
                }
            }
            i += 1
        }

        guard startOffsets.count >= 2 else {
            // Giới hạn bộ đệm tránh phình RAM nếu luồng rác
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

        // Chuyển Annex-B -> AVCC (4-byte big-endian length prefix)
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

/// Phát trực tiếp màn hình Android Box qua luồng nhị phân H.264 ("exec:screenrecord" — tương đương adb exec-out,
/// không bị PTY chèn \r\n làm hỏng video) kết hợp kênh điều khiển cảm ứng/phím tách riêng.
@MainActor
final class ScreenStreamService: ObservableObject {
    @Published private(set) var isStreaming = false
    @Published private(set) var isConnecting = false
    @Published private(set) var hasVideoFrame = false
    @Published private(set) var statusMessage = "Chưa kết nối"
    @Published private(set) var diagnosticText = ""
    @Published private(set) var fps: Int = 0
    @Published private(set) var receivedKB: Int = 0
    @Published private(set) var deviceSize: CGSize = CGSize(width: 1920, height: 1080)
    @Published private(set) var errorMessage: String?

    let displayLayer = AVSampleBufferDisplayLayer()

    private let keyStore = ADBKeyStore()
    private let parser = H264AnnexBParser()
    private var videoClient: DirectADBClient?
    private var controlClient: DirectADBClient?
    private var streamTask: Task<Void, Never>?
    private var controlQueue: [String] = []
    private var isFlushingControl = false
    private let stopFlag = AtomicStopFlag()

    private struct StreamProfile {
        let label: String
        let command: String
        let useExec: Bool
    }

    private static let profiles: [StreamProfile] = [
        StreamProfile(
            label: "exec 720p",
            command: "screenrecord --output-format=h264 --size 1280x720 --bit-rate 2000000 --time-limit 180 -",
            useExec: true
        ),
        StreamProfile(
            label: "exec 480p",
            command: "screenrecord --output-format=h264 --size 854x480 --bit-rate 1200000 --time-limit 180 -",
            useExec: true
        ),
        StreamProfile(
            label: "exec gốc",
            command: "screenrecord --output-format=h264 --time-limit 180 -",
            useExec: true
        ),
        StreamProfile(
            label: "shell raw",
            command: "stty raw -echo; screenrecord --output-format=h264 --time-limit 180 -",
            useExec: false
        )
    ]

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
                    self.statusMessage = "Đang phát trực tiếp"
                }
                if let measuredFPS {
                    self.fps = measuredFPS
                }
            }
        }

        parser.onStats = { [weak self] bytes, gotSPS, gotPPS, textPreview in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.receivedKB = bytes / 1024
                if !textPreview.isEmpty {
                    self.diagnosticText = textPreview
                } else if !self.hasVideoFrame {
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
        diagnosticText = "Đang mở luồng H.264 nhị phân (exec:)…"
        statusMessage = "Đang kết nối \(box.host)…"
        parser.reset()

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                let keyPair = try self.keyStore.loadOrCreate()

                // 1. Kênh điều khiển cảm ứng & phím tách riêng
                let ctrl = DirectADBClient(
                    host: box.host,
                    port: box.port,
                    privateKey: keyPair.privateKey,
                    publicKey: keyPair.publicKey
                )
                try await ctrl.connect(timeout: 15)
                if self.stopFlag.isStopped {
                    ctrl.close()
                    return
                }
                self.controlClient = ctrl

                // Lấy độ phân giải thật của Box để ánh xạ chạm chính xác 1:1
                if let sizeOut = try? await ctrl.executeShell("wm size", timeout: 5),
                   let parsed = Self.parseWMSize(sizeOut) {
                    self.deviceSize = parsed
                }

                // 2. Kênh video H.264 nhị phân thời gian thực
                var profileIndex = 0
                let h264Parser = self.parser
                let stopFlag = self.stopFlag

                while !stopFlag.isStopped {
                    let profile = Self.profiles[min(profileIndex, Self.profiles.count - 1)]
                    self.diagnosticText = "Thử chế độ: \(profile.label)"
                    self.statusMessage = "Đang mở màn hình (\(profile.label))…"
                    h264Parser.reset()

                    let vid = DirectADBClient(
                        host: box.host,
                        port: box.port,
                        privateKey: keyPair.privateKey,
                        publicKey: keyPair.publicKey
                    )
                    do {
                        try await vid.connect(timeout: 15)
                        if stopFlag.isStopped {
                            vid.close()
                            break
                        }
                        self.videoClient = vid
                        self.isStreaming = true

                        let startTime = Date()
                        try await vid.streamShell(
                            profile.command,
                            useExec: profile.useExec,
                            shouldStop: { stopFlag.isStopped },
                            onChunk: { chunk in
                                h264Parser.append(chunk)
                            }
                        )
                        vid.close()
                        self.videoClient = nil

                        if stopFlag.isStopped { break }
                        let ranSeconds = Date().timeIntervalSince(startTime)
                        if !self.hasVideoFrame || ranSeconds < 3 {
                            if profileIndex + 1 < Self.profiles.count {
                                profileIndex += 1
                                continue
                            } else {
                                let detail = self.diagnosticText.isEmpty ? "Android Box không hỗ trợ screenrecord --output-format=h264 hoặc chặn quay màn hình." : self.diagnosticText
                                throw NSError(domain: "ADBBOX", code: -1, userInfo: [NSLocalizedDescriptionKey: detail])
                            }
                        } else {
                            // Nối lại mượt sau mỗi chu kỳ 180s của screenrecord
                            try? await Task.sleep(nanoseconds: 150_000_000)
                        }
                    } catch {
                        vid.close()
                        self.videoClient = nil
                        if stopFlag.isStopped { break }
                        if !self.hasVideoFrame && profileIndex + 1 < Self.profiles.count {
                            profileIndex += 1
                        } else {
                            throw error
                        }
                    }
                }
            } catch {
                if !self.stopFlag.isStopped {
                    self.isConnecting = false
                    self.isStreaming = false
                    self.errorMessage = error.localizedDescription
                    self.statusMessage = "Không nhận được hình ảnh"
                }
            }
        }
    }

    func stop() {
        stopFlag.set(true)
        streamTask?.cancel()
        streamTask = nil
        videoClient?.close()
        videoClient = nil
        controlClient?.close()
        controlClient = nil
        controlQueue.removeAll()
        isFlushingControl = false
        isStreaming = false
        isConnecting = false
        hasVideoFrame = false
        fps = 0
        receivedKB = 0
        parser.reset()
        displayLayer.flushAndRemoveImage()
        statusMessage = "Đã thoát điều khiển"
    }

    // MARK: - Điều khiển cảm ứng & phím (chạy bất đồng bộ qua kênh control tách riêng)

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
                if let ctrl = self.controlClient, ctrl.isConnected {
                    _ = try? await ctrl.executeShell(cmd, timeout: 4)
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
