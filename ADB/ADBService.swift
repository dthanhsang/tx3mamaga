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
    private var shellCountOnConnection = 0

    static let muteYouTubeCommand = "pm disable --user 0 com.kingroot.kinguser/com.kingroot.common.utils.system.monitor.top.TopAppMonitorAccessibilityService && settings delete secure enabled_accessibility_services && settings put secure accessibility_enabled 0"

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

    private func makeConnection(host: String, port: UInt16, timeout: TimeInterval = 45) async throws -> AdbConnection {
        let keyPair = try keyStore.loadOrCreate()
        var builder = AdbConnection.Builder()
        _ = builder.setHost(host)
        _ = builder.setPort(port)
        _ = builder.setKeyPair(keyPair)
        _ = builder.setDeviceName("ADBBox-iPhone")
        let adb = try builder.build()

        let ok = try await adb.connect(timeout: timeout, throwOnUnauthorised: false)
        guard ok else {
            await adb.close()
            throw NSError(
                domain: "ADB",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "cannot authenticate \(host):\(port)"]
            )
        }
        return adb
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
            let adb = try await makeConnection(host: cleanHost, port: box.port, timeout: 45)
            connection = adb
            connectedBox = box
            shellCountOnConnection = 0
            statusText = "Đã kết nối · \(box.nickname)"
            let msg = "connected to \(targetAddress)"
            liveBoxOutput = "C:\\> adb connect \(targetAddress)\n\(msg)"
            log(.output, msg)
            return true
        } catch {
            connection = nil
            connectedBox = nil
            shellCountOnConnection = 0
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
        shellCountOnConnection = 0
        if !silent {
            statusText = "Chưa kết nối"
        }
    }

    /// Phím tắt Tắt tiếng YouTube đọc (bỏ qua B1 nếu đã kết nối, chạy nguyên 1 dòng lệnh giống trên Windows CMD)
    @discardableResult
    func runMuteYouTubeReading(targetBox: AndroidBox?) async -> Bool {
        if connectedBox == nil {
            guard let box = targetBox else {
                let msg = "error: no devices/emulators found — hãy nhập IP hợp lệ trước."
                lastError = msg
                log(.error, msg)
                return false
            }
            let connected = await connect(to: box)
            guard connected else { return false }
        } else if let current = connectedBox {
            log(.output, "already connected to \(current.address)")
        }

        return (await runRawShell(Self.muteYouTubeCommand, recordHistory: true))?.succeeded ?? false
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
        let succeeded: Bool
    }

    /// Luôn đảm bảo mở phiên ADB sạch nếu stream trước đã dùng (tránh lỗi chỉ gửi được 1 lần trên SwiftADB)
    private func ensureFreshConnection(for box: AndroidBox) async throws -> AdbConnection {
        if let current = connection, shellCountOnConnection == 0 {
            return current
        }
        if let old = connection {
            await old.close()
            connection = nil
        }
        let fresh = try await makeConnection(host: box.host, port: box.port, timeout: 15)
        connection = fresh
        shellCountOnConnection = 0
        return fresh
    }

    private func runRawShell(_ command: String, recordHistory: Bool) async -> RawShellResult? {
        guard let box = connectedBox else {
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

        // Gửi trực tiếp lệnh sạch xuống Android adbd (không bọc subshell / không dùng dấu ngoặc kép ")
        let safeCommand = command.replacingOccurrences(of: "\"", with: "'")

        do {
            let outputText = try await sendShellOnce(box: box, command: safeCommand)
            let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
            let cleaned = outputText.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasError = Self.looksLikeError(cleaned)
            let succeeded = !hasError

            let displayOutput = cleaned.isEmpty
                ? "(OK — lệnh đã thực thi, không có văn bản trả về)"
                : cleaned

            liveBoxOutput = "C:\\> \(cmdDisplay)\n\(displayOutput)"

            if recordHistory {
                commandHistory.insert(
                    CommandEntry(
                        command: command,
                        output: displayOutput,
                        succeeded: succeeded,
                        exitCode: nil,
                        durationMs: elapsedMs
                    ),
                    at: 0
                )
                if commandHistory.count > 60 { commandHistory.removeSubrange(60...) }
            }

            log(succeeded ? .output : .error, "\(displayOutput)\n[\(elapsedMs) ms]")
            return RawShellResult(output: cleaned, succeeded: succeeded)
        } catch {
            // Thử kết nối lại 1 lần duy nhất nếu socket cũ bị Box đóng đột ngột
            do {
                if let old = connection {
                    await old.close()
                    connection = nil
                }
                shellCountOnConnection = 0
                let outputText = try await sendShellOnce(box: box, command: safeCommand)
                let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
                let cleaned = outputText.trimmingCharacters(in: .whitespacesAndNewlines)
                let hasError = Self.looksLikeError(cleaned)
                let succeeded = !hasError
                let displayOutput = cleaned.isEmpty
                    ? "(OK — lệnh đã thực thi, không có văn bản trả về)"
                    : cleaned

                liveBoxOutput = "C:\\> \(cmdDisplay)\n\(displayOutput)"
                if recordHistory {
                    commandHistory.insert(
                        CommandEntry(
                            command: command,
                            output: displayOutput,
                            succeeded: succeeded,
                            exitCode: nil,
                            durationMs: elapsedMs
                        ),
                        at: 0
                    )
                    if commandHistory.count > 60 { commandHistory.removeSubrange(60...) }
                }
                log(succeeded ? .output : .error, "\(displayOutput)\n[\(elapsedMs) ms]")
                return RawShellResult(output: cleaned, succeeded: succeeded)
            } catch let retryError {
                let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
                let message = Self.friendlyMessage(retryError, address: box.address)
                lastError = message
                liveBoxOutput = "C:\\> \(cmdDisplay)\n\(message)"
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
    }

    private func sendShellOnce(box: AndroidBox, command: String) async throws -> String {
        let adb = try await ensureFreshConnection(for: box)
        shellCountOnConnection += 1

        let args = Self.shellArgs(for: command)
        let stream = try await adb.open(service: .shell, args: args)
        var rawData = Data()
        let deadline = Date().addingTimeInterval(12)

        while Date() < deadline {
            do {
                let chunk = try await stream.read()
                if chunk.isEmpty { break }
                rawData.append(chunk)
                if rawData.count > 1_000_000 { break }
            } catch {
                if !(await stream.getIsClosed()) && rawData.isEmpty {
                    try? await stream.close()
                    throw error
                }
                break
            }
            if await stream.getIsClosed() { break }
        }
        try? await stream.close()

        return String(data: rawData, encoding: .utf8) ?? ""
    }

    private static func looksLikeError(_ text: String) -> Bool {
        let patterns = [
            "SecurityException",
            "IllegalArgumentException",
            "Error:",
            "Failure [",
            "Permission denied",
            "inaccessible or not found",
            "Unknown package",
            "not found",
            "unknown command"
        ]
        return patterns.contains { text.localizedCaseInsensitiveContains($0) }
    }


    /// Tách tham số đúng theo cách SwiftADB dựng lệnh inline shell:
    /// - SwiftADB tự bọc phần tử chứa khoảng trắng bằng dấu "..." (và cấm dấu " bên trong).
    /// - Nếu truyền nguyên 1 chuỗi args: [cmd], /system/bin/sh sẽ coi cả câu lệnh là 1 tên file -> lỗi "not found".
    private static func shellArgs(for command: String) -> [String] {
        let clean = command
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\"", with: "'")

        let shellOperators = ["&&", "||", ";", "|", ">", "<", "$("]
        if shellOperators.contains(where: { clean.contains($0) }) {
            return ["sh", "-c", clean]
        }

        let tokens = tokenize(clean)
        return tokens.isEmpty ? [clean] : tokens
    }

    private static func tokenize(_ input: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inSingleQuote = false

        for ch in input {
            if ch == "'" {
                inSingleQuote.toggle()
            } else if ch.isWhitespace && !inSingleQuote {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }

    private static func normalizedShellCommand(_ value: String) -> String {
        var command = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if command.hasPrefix("adb shell ") {
            command = String(command.dropFirst("adb shell ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if command == "adb shell" {
            return ""
        } else if command.hasPrefix("adb ") {
            // Người dùng dán nhầm "adb getprop ..." thay vì "adb shell getprop ..."
            let rest = String(command.dropFirst("adb ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            let knownShellPrefixes = ["getprop", "setprop", "settings", "pm ", "am ", "dumpsys", "echo", "ls", "cat", "rm ", "reboot", "input "]
            if knownShellPrefixes.contains(where: { rest.hasPrefix($0) }) {
                command = rest
            }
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
