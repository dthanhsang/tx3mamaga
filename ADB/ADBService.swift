import Foundation
import Combine
import SwiftADB

@MainActor
final class ADBService: ObservableObject {
    @Published private(set) var connectedBox: AndroidBox?
    @Published private(set) var isConnecting = false
    @Published private(set) var isExecuting = false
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
            "Tắt TopAppMonitorAccessibilityService",
            "pm disable --user 0 com.kingroot.kinguser/com.kingroot.common.utils.system.monitor.top.TopAppMonitorAccessibilityService"
        ),
        (
            "Xóa enabled_accessibility_services",
            "settings delete secure enabled_accessibility_services"
        ),
        (
            "Đặt accessibility_enabled = 0",
            "settings put secure accessibility_enabled 0"
        )
    ]

    func log(_ level: ADBLogLevel, _ message: String, command: String? = nil) {
        logs.insert(ADBLogEntry(level: level, message: message, command: command), at: 0)
        if logs.count > 250 {
            logs.removeSubrange(250...)
        }
    }

    func clearLogs() {
        logs.removeAll()
        liveBoxOutput = ""
        log(.info, "Đã xóa nhật ký.")
    }

    func exportLogsText() -> String {
        logs.reversed().map(\.formattedLine).joined(separator: "\n")
    }

    @discardableResult
    func connect(to box: AndroidBox) async -> Bool {
        guard !isConnecting else {
            log(.warning, "Đang có tiến trình kết nối khác tới \(box.address).")
            return false
        }
        let cleanHost = box.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanHost.isEmpty, box.port > 0 else {
            let msg = "Địa chỉ IP hoặc cổng không hợp lệ (\(cleanHost):\(box.port))."
            lastError = msg
            statusText = "IP/Port lỗi"
            log(.error, msg)
            return false
        }

        let targetAddress = "\(cleanHost):\(box.port)"

        // Nếu đang kết nối đúng địa chỉ này thì báo kiểu Windows CMD
        if let current = connectedBox, current.address == targetAddress, connection != nil {
            log(.command, "adb connect \(targetAddress)", command: "adb connect \(targetAddress)")
            log(.output, "already connected to \(targetAddress)")
            liveBoxOutput = "C:\\> adb connect \(targetAddress)\nalready connected to \(targetAddress)"
            statusText = "Đã kết nối · \(current.nickname)"
            return true
        }

        await disconnect(silent: true)
        isConnecting = true
        lastError = nil
        statusText = "Đang kết nối…"
        log(.command, "adb connect \(targetAddress)", command: "adb connect \(targetAddress)")
        defer { isConnecting = false }

        do {
            let keyPair = try keyStore.loadOrCreate()

            var builder = AdbConnection.Builder()
            _ = builder.setHost(cleanHost)
            _ = builder.setPort(box.port)
            _ = builder.setKeyPair(keyPair)
            _ = builder.setDeviceName("ADBBox-iPhone")
            let adb = try builder.build()

            let ok = try await adb.connect(timeout: 45, throwOnUnauthorised: false)
            guard ok else {
                await adb.close()
                throw NSError(
                    domain: "ADB",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "cannot authenticate \(targetAddress)"]
                )
            }

            connection = adb
            connectedBox = box
            statusText = "Đã kết nối · \(box.nickname)"
            let msg = "connected to \(targetAddress)"
            liveBoxOutput = "C:\\> adb connect \(targetAddress)\n\(msg)"
            log(.output, msg)
            return true
        } catch {
            connection = nil
            connectedBox = nil
            statusText = "Kết nối thất bại"
            let message = Self.friendlyMessage(error, address: targetAddress)
            lastError = message
            liveBoxOutput = "C:\\> adb connect \(targetAddress)\n\(message)"
            log(.error, message)
            return false
        }
    }

    func disconnect(silent: Bool = false) async {
        let prevAddress = connectedBox?.address
        if let connection {
            await connection.close()
            if !silent {
                log(.command, "adb disconnect", command: "adb disconnect")
                let msg = prevAddress.map { "disconnected \($0)" } ?? "disconnected everything"
                log(.output, msg)
                liveBoxOutput = "C:\\> adb disconnect\n\(msg)"
            }
        }
        connection = nil
        connectedBox = nil
        if !silent {
            statusText = "Chưa kết nối"
        }
    }

    /// Phím tắt Tắt tiếng YouTube đọc (tự bỏ qua B1 nếu đã kết nối, chạy tuần tự 3 lệnh)
    func runMuteYouTubeReading(targetBox: AndroidBox?) async {
        if connectedBox == nil {
            guard let box = targetBox else {
                let msg = "Chưa kết nối ADB và chưa có IP hợp lệ cho adb connect."
                lastError = msg
                log(.error, msg)
                return
            }
            let connected = await connect(to: box)
            guard connected else { return }
        } else if let current = connectedBox {
            log(.output, "already connected to \(current.address)")
        }

        var okCount = 0
        for step in Self.muteYouTubeSteps {
            if let res = await runRawShell(step.command, recordHistory: true), res.succeeded {
                okCount += 1
            }
        }
        if okCount == Self.muteYouTubeSteps.count {
            log(.info, "Hoàn tất tắt tiếng YouTube đọc (\(okCount)/\(Self.muteYouTubeSteps.count) lệnh OK).")
        } else {
            log(.warning, "Tắt tiếng YouTube đọc xong: \(okCount)/\(Self.muteYouTubeSteps.count) lệnh OK. Xem chi tiết phản hồi bên dưới.")
        }
    }

    func execute(_ rawCommand: String) async {
        let command = Self.normalizedShellCommand(rawCommand)
        guard !command.isEmpty else {
            log(.warning, "Bỏ qua lệnh rỗng.")
            return
        }
        _ = await runRawShell(command, recordHistory: true)
    }

    private struct RawShellResult {
        let output: String
        let exitCode: Int?
        let succeeded: Bool
    }

    private func runRawShell(_ command: String, recordHistory: Bool) async -> RawShellResult? {
        guard let connection else {
            let msg = "error: no devices/emulators found"
            lastError = "Hãy kết nối Android Box trước khi gửi lệnh."
            log(.error, msg, command: "adb shell \(command)")
            return nil
        }
        guard !isExecuting else {
            log(.warning, "Đang thực thi lệnh khác, vui lòng đợi.", command: command)
            return nil
        }

        isExecuting = true
        lastError = nil
        let cmdDisplay = "adb shell \(command)"
        liveBoxOutput = "C:\\> \(cmdDisplay)"
        let start = Date()
        log(.command, cmdDisplay, command: cmdDisplay)
        defer { isExecuting = false }

        // QUAN TRỌNG: SwiftADB từ chối dấu ngoặc kép (") trong inline shell.
        // Không dùng bất kỳ dấu " nào khi bọc lệnh.
        let safeCommand = command.replacingOccurrences(of: "\"", with: "'")
        let wrappedCommand = "(\(safeCommand)); echo; echo \(Self.exitSentinel)$?"

        do {
            let stream = try await connection.open(service: .shell, args: [wrappedCommand])
            var rawData = Data()

            while true {
                do {
                    let chunk = try await stream.read()
                    if chunk.isEmpty { break }
                    rawData.append(chunk)

                    if rawData.count > 1_000_000 {
                        log(.warning, "Phản hồi vượt 1 MB, tự động dừng đọc.")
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
                ? (exitCode == 0 ? "(OK — không có nội dung trả về)" : "(Không có dữ liệu trả về)")
                : cleanOutput

            let exitTag = exitCode.map { "exit \($0)" } ?? "exit ?"
            liveBoxOutput = "C:\\> \(cmdDisplay)\n\(displayOutput)\n[\(exitTag) · \(elapsedMs) ms]"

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
                if commandHistory.count > 60 { commandHistory.removeSubrange(60...) }
            }

            log(succeeded ? .output : .error, "\(displayOutput)\n[\(exitTag) · \(elapsedMs) ms]")
            return RawShellResult(output: cleanOutput, exitCode: exitCode, succeeded: succeeded)
        } catch {
            let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
            let message = Self.friendlyMessage(error, address: connectedBox?.address ?? "")
            lastError = message
            liveBoxOutput = "C:\\> \(cmdDisplay)\n\(message)\n[error · \(elapsedMs) ms]"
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
            log(.error, "\(message) (\(elapsedMs) ms)")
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
        } else if command == "adb shell" {
            return ""
        }
        if command.count >= 2,
           ((command.hasPrefix("\"") && command.hasSuffix("\"")) || (command.hasPrefix("'") && command.hasSuffix("'"))) {
            command.removeFirst()
            command.removeLast()
            command = command.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return command.replacingOccurrences(of: "\"", with: "'")
    }

    private static func friendlyMessage(_ error: Error, address: String) -> String {
        let message = error.localizedDescription
        if message.localizedCaseInsensitiveContains("timeout") || message.localizedCaseInsensitiveContains("timed out") {
            return "failed to connect to '\(address)': timeout (kiểm tra IP, cổng và quyền Local Network)"
        }
        if message.localizedCaseInsensitiveContains("authentication") || message.localizedCaseInsensitiveContains("unauthorized") {
            return "cannot authenticate '\(address)': hãy nhấn Allow USB/Network debugging trên Box"
        }
        if message.localizedCaseInsensitiveContains("refused") {
            return "cannot connect to \(address): connection refused (Box chưa mở ADB TCP)"
        }
        if message.localizedCaseInsensitiveContains("no route") || message.localizedCaseInsensitiveContains("unreachable") {
            return "cannot connect to \(address): host unreachable (kiểm tra cùng Wi-Fi)"
        }
        return message
    }
}
