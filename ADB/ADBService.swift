import Foundation
import Combine
import SwiftADB

@MainActor
final class ADBService: ObservableObject {
    @Published private(set) var connectedBox: AndroidBox?
    @Published private(set) var isConnecting = false
    @Published private(set) var isExecuting = false
    @Published private(set) var youtubeMuteStatus: YouTubeMuteStatus = .unknown
    @Published private(set) var liveBoxOutput: String = ""
    @Published var statusText = "Chưa kết nối"
    @Published var lastError: String?
    @Published var commandHistory: [CommandEntry] = []
    @Published private(set) var logs: [ADBLogEntry] = []

    private let keyStore = ADBKeyStore()
    private var connection: AdbConnection?

    static let exitSentinel = "__ADBBX_EXIT:"
    static let muteYouTubeSteps: [(label: String, command: String)] = [
        (
            "Tắt dịch vụ TopAppMonitorAccessibilityService",
            "pm disable --user 0 com.kingroot.kinguser/com.kingroot.common.utils.system.monitor.top.TopAppMonitorAccessibilityService"
        ),
        (
            "Xóa danh sách enabled_accessibility_services",
            "settings delete secure enabled_accessibility_services"
        ),
        (
            "Đặt accessibility_enabled = 0",
            "settings put secure accessibility_enabled 0"
        )
    ]

    func log(_ level: ADBLogLevel, _ message: String, command: String? = nil) {
        logs.insert(ADBLogEntry(level: level, message: message, command: command), at: 0)
        if logs.count > 400 {
            logs = Array(logs.prefix(400))
        }
    }

    func clearLogs() {
        logs.removeAll()
        liveBoxOutput = ""
        log(.info, "Đã xóa nhật ký ADB.")
    }

    func exportLogsText() -> String {
        logs.reversed().map(\.formattedLine).joined(separator: "\n")
    }

    @discardableResult
    func connect(to box: AndroidBox) async -> Bool {
        guard !isConnecting else {
            log(.warning, "Đang có tiến trình kết nối khác, bỏ qua yêu cầu tới \(box.address).")
            return false
        }
        let cleanHost = box.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanHost.isEmpty, box.port > 0 else {
            let msg = "Địa chỉ IP hoặc cổng ADB không hợp lệ (\(cleanHost):\(box.port))."
            lastError = msg
            statusText = "Thông tin không hợp lệ"
            log(.error, msg)
            return false
        }

        await disconnect(silent: true)
        isConnecting = true
        lastError = nil
        youtubeMuteStatus = .unknown
        statusText = "Đang kết nối \(cleanHost):\(box.port)…"
        log(.info, "Bắt đầu kết nối ADB tới \(cleanHost):\(box.port) (\(box.nickname))")
        defer { isConnecting = false }

        do {
            log(.info, "Đang tải hoặc tạo khóa RSA 2048-bit trong Keychain…")
            let keyPair = try keyStore.loadOrCreate()

            var builder = AdbConnection.Builder()
            _ = builder.setHost(cleanHost)
            _ = builder.setPort(box.port)
            _ = builder.setKeyPair(keyPair)
            _ = builder.setDeviceName("ADBBox-iPhone")
            let adb = try builder.build()

            log(.info, "Đang gửi bắt tay ADB (timeout 45s). Lần đầu hãy nhấn Allow trên Android Box.")
            let ok = try await adb.connect(timeout: 45, throwOnUnauthorised: false)
            guard ok else {
                await adb.close()
                throw NSError(
                    domain: "ADB",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Thiết bị không chấp nhận xác thực ADB."]
                )
            }

            connection = adb
            connectedBox = box
            statusText = "Đã kết nối · \(box.nickname)"
            log(.output, "Kết nối ADB thành công tới \(cleanHost):\(box.port).")
            await checkYouTubeReadingStatus()
            return true
        } catch {
            connection = nil
            connectedBox = nil
            youtubeMuteStatus = .unknown
            statusText = "Kết nối thất bại"
            let message = Self.friendlyMessage(error)
            lastError = message
            log(.error, "Kết nối thất bại: \(message) [\(error.localizedDescription)]")
            return false
        }
    }

    func disconnect(silent: Bool = false) async {
        if let connection {
            await connection.close()
            if !silent {
                log(.info, "Đã ngắt kết nối ADB.")
            }
        }
        connection = nil
        connectedBox = nil
        youtubeMuteStatus = .unknown
        liveBoxOutput = ""
        statusText = "Chưa kết nối"
    }

    /// Tự kiểm tra xem dịch vụ trợ năng / tiếng YouTube đọc đã tắt trên Android Box hay chưa
    func checkYouTubeReadingStatus() async {
        guard connectedBox != nil else {
            youtubeMuteStatus = .unknown
            return
        }
        youtubeMuteStatus = .checking
        log(.info, "Tự động kiểm tra trạng thái tắt tiếng YouTube đọc trên Box…")

        let probeCmd = "echo ENABLED=$(settings get secure accessibility_enabled); echo SERVICES=$(settings get secure enabled_accessibility_services)"
        guard let result = await runRawShell(probeCmd, recordHistory: false, silentLogStart: true) else {
            youtubeMuteStatus = .failed(detail: "Không nhận được phản hồi kiểm tra từ Box.")
            return
        }

        let lines = result.output.split(whereSeparator: \.isNewline).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        let enabledVal = lines.first(where: { $0.hasPrefix("ENABLED=") }).map { String($0.dropFirst("ENABLED=".count)) } ?? ""
        let servicesVal = lines.first(where: { $0.hasPrefix("SERVICES=") }).map { String($0.dropFirst("SERVICES=".count)) } ?? ""

        let hasTopApp = servicesVal.localizedCaseInsensitiveContains("TopAppMonitorAccessibilityService")
            || servicesVal.localizedCaseInsensitiveContains("kingroot")
        let isAccessibilityOn = enabledVal == "1"

        if !hasTopApp && (enabledVal == "0" || enabledVal == "null" || enabledVal.isEmpty) {
            let detail = "Trợ năng: \(enabledVal.isEmpty ? "0" : enabledVal) · Không còn dịch vụ đọc."
            youtubeMuteStatus = .muted(detail: detail)
            log(.output, "Kiểm tra: ĐÃ TẮT tiếng YouTube đọc (\(detail)).")
        } else if !isAccessibilityOn && !hasTopApp {
            let detail = "Trợ năng đang tắt (\(enabledVal))."
            youtubeMuteStatus = .muted(detail: detail)
            log(.output, "Kiểm tra: ĐÃ TẮT tiếng YouTube đọc (\(detail)).")
        } else {
            let detail = "ENABLED=\(enabledVal.isEmpty ? "?" : enabledVal), SERVICES=\(servicesVal.isEmpty ? "trống" : servicesVal)"
            youtubeMuteStatus = .active(detail: detail)
            log(.warning, "Kiểm tra: CHƯA TẮT tiếng YouTube đọc (\(detail)). Gợi ý chạy lệnh tắt.")
        }
    }

    /// Chạy phím tắt Tắt tiếng YouTube đọc (tự bỏ qua B1 nếu đã kết nối, tách riêng 3 lệnh để biết rõ từng bước)
    func runMuteYouTubeReading(targetBox: AndroidBox?) async {
        log(.info, "Bắt đầu phím tắt: Tắt tiếng YouTube đọc")
        if connectedBox == nil {
            guard let box = targetBox else {
                let msg = "Chưa kết nối ADB và chưa có IP hợp lệ cho B1 (adb connect ip)."
                lastError = msg
                log(.error, msg)
                return
            }
            log(.command, "B1: Kết nối ADB tới \(box.address)", command: "adb connect \(box.address)")
            let connected = await connect(to: box)
            guard connected else {
                log(.error, "Dừng phím tắt vì B1 kết nối thất bại.")
                return
            }
        } else if let current = connectedBox {
            log(.info, "Bỏ qua B1 vì đã kết nối ADB tới \(current.address).")
        }

        var anySuccess = false
        for (idx, step) in Self.muteYouTubeSteps.enumerated() {
            log(.info, "B2.\(idx + 1): \(step.label)")
            if let res = await runRawShell(step.command, recordHistory: true, silentLogStart: false), res.succeeded {
                anySuccess = true
            }
        }

        if anySuccess {
            await checkYouTubeReadingStatus()
        } else {
            log(.warning, "Các lệnh tắt đều trả về lỗi — hãy kiểm tra chi tiết phản hồi trong LogADB.")
        }
    }

    func execute(_ rawCommand: String) async {
        let command = Self.normalizedShellCommand(rawCommand)
        guard !command.isEmpty else {
            log(.warning, "Bỏ qua lệnh rỗng.")
            return
        }
        _ = await runRawShell(command, recordHistory: true, silentLogStart: false)
    }

    private struct RawShellResult {
        let output: String
        let exitCode: Int?
        let succeeded: Bool
    }

    private func runRawShell(_ command: String, recordHistory: Bool, silentLogStart: Bool) async -> RawShellResult? {
        guard let connection else {
            let msg = "Hãy kết nối Android Box trước khi gửi lệnh."
            lastError = msg
            log(.error, msg, command: command)
            return nil
        }
        guard !isExecuting else {
            log(.warning, "Đang thực thi lệnh khác, vui lòng đợi.", command: command)
            return nil
        }

        isExecuting = true
        lastError = nil
        liveBoxOutput = ""
        let start = Date()
        if !silentLogStart {
            log(.command, "Gửi lệnh qua ADB shell", command: command)
        }
        defer { isExecuting = false }

        // Bọc lệnh với sentinel để ép Box luôn trả stdout + exit code thực
        let wrappedCommand = "(\(command)); echo \"\"; echo \"\(Self.exitSentinel)$?\""

        do {
            let stream = try await connection.open(service: .shell, args: [wrappedCommand])
            var rawData = Data()

            while true {
                do {
                    let chunk = try await stream.read()
                    if chunk.isEmpty { break }
                    rawData.append(chunk)

                    if let text = String(data: chunk, encoding: .utf8) {
                        let cleanedLive = text
                            .replacingOccurrences(of: Self.exitSentinel, with: "[exit=")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !cleanedLive.isEmpty {
                            liveBoxOutput += (liveBoxOutput.isEmpty ? "" : "\n") + cleanedLive
                        }
                    }

                    if rawData.count > 2_000_000 {
                        log(.warning, "Phản hồi vượt 2 MB, tự động dừng đọc.", command: command)
                        break
                    }
                    if let currentStr = String(data: rawData, encoding: .utf8),
                       currentStr.contains(Self.exitSentinel),
                       currentStr.hasSuffix("\n") || currentStr.hasSuffix("\r") {
                        break
                    }
                } catch {
                    if !(await stream.getIsClosed()) && rawData.isEmpty {
                        throw error
                    }
                    break
                }
                if await stream.getIsClosed() { break }
            }
            try? await stream.close()

            let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
            let rawText = String(data: rawData, encoding: .utf8) ?? "(Không giải mã được UTF-8)"
            let (cleanOutput, exitCode) = Self.parseSentinel(from: rawText)
            let hasErrorKeyword = Self.looksLikeError(cleanOutput)
            let succeeded: Bool
            if let exitCode {
                succeeded = (exitCode == 0) && !hasErrorKeyword
            } else {
                succeeded = !hasErrorKeyword
            }

            let displayOutput = cleanOutput.isEmpty
                ? (exitCode == 0 ? "(Thành công — không có dữ liệu in ra)" : "(Không có dữ liệu trả về từ Box)")
                : cleanOutput

            if recordHistory {
                commandHistory.insert(
                    CommandEntry(
                        command: command,
                        output: displayOutput,
                        succeeded: succeeded,
                        exitCode: exitCode,
                        durationMs: elapsedMs
                    ),
                    at: 0
                )
                if commandHistory.count > 100 { commandHistory = Array(commandHistory.prefix(100)) }
            }

            let exitBadge = exitCode.map { "exit \($0)" } ?? "không rõ exit"
            let logLevel: ADBLogLevel = succeeded ? .output : .error
            log(logLevel, "Box phản hồi [\(exitBadge) · \(elapsedMs) ms]:\n\(displayOutput)", command: command)
            return RawShellResult(output: cleanOutput, exitCode: exitCode, succeeded: succeeded)
        } catch {
            let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
            let message = Self.friendlyMessage(error)
            lastError = message
            if recordHistory {
                commandHistory.insert(
                    CommandEntry(
                        command: command,
                        output: message,
                        succeeded: false,
                        exitCode: nil,
                        durationMs: elapsedMs
                    ),
                    at: 0
                )
            }
            log(.error, "Lỗi sau \(elapsedMs) ms: \(message) [\(error.localizedDescription)]", command: command)
            return nil
        }
    }

    private static func parseSentinel(from rawText: String) -> (output: String, exitCode: Int?) {
        var lines = rawText.components(separatedBy: .newlines)
        var exitCode: Int?
        if let idx = lines.lastIndex(where: { $0.contains(exitSentinel) }) {
            let line = lines[idx]
            if let range = line.range(of: exitSentinel) {
                let codeStr = line[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
                exitCode = Int(codeStr)
            }
            lines.remove(at: idx)
        }
        let cleaned = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (cleaned, exitCode)
    }

    private static func looksLikeError(_ text: String) -> Bool {
        let patterns = [
            "SecurityException",
            "IllegalArgumentException",
            "Error:",
            "Failure [",
            "Permission denied",
            "inaccessible or not found",
            "Unknown package"
        ]
        return patterns.contains { text.localizedCaseInsensitiveContains($0) }
    }

    private static func normalizedShellCommand(_ value: String) -> String {
        var command = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if command.hasPrefix("adb shell ") {
            command = String(command.dropFirst("adb shell ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if command.count >= 2,
               ((command.hasPrefix("\"") && command.hasSuffix("\"")) || (command.hasPrefix("'") && command.hasSuffix("'"))) {
                command.removeFirst()
                command.removeLast()
                command = command.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else if command == "adb shell" {
            command = ""
        }
        return command
    }

    private static func friendlyMessage(_ error: Error) -> String {
        let message = error.localizedDescription
        if message.localizedCaseInsensitiveContains("timeout") || message.localizedCaseInsensitiveContains("timed out") {
            return "Hết thời gian chờ. Kiểm tra IP, cổng ADB và quyền Local Network."
        }
        if message.localizedCaseInsensitiveContains("authentication") || message.localizedCaseInsensitiveContains("unauthorized") {
            return "Xác thực bị từ chối. Kiểm tra hộp thoại Allow debugging trên Android Box."
        }
        if message.localizedCaseInsensitiveContains("refused") {
            return "Kết nối bị từ chối. Android Box chưa bật ADB over TCP/IP ở cổng này."
        }
        if message.localizedCaseInsensitiveContains("no route") || message.localizedCaseInsensitiveContains("unreachable") {
            return "Không định tuyến được tới thiết bị. Kiểm tra iPhone và Android Box có cùng mạng Wi-Fi không."
        }
        return message
    }
}
