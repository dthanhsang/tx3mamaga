import Foundation
import Combine
import SwiftADB

@MainActor
final class ADBService: ObservableObject {
    @Published private(set) var connectedBox: AndroidBox?
    @Published private(set) var isConnecting = false
    @Published private(set) var isExecuting = false
    @Published var statusText = "Chưa kết nối"
    @Published var lastError: String?
    @Published var commandHistory: [CommandEntry] = []
    @Published private(set) var logs: [ADBLogEntry] = []

    private let keyStore = ADBKeyStore()
    private var connection: AdbConnection?

    static let muteYouTubeReadingCommand = "pm disable --user 0 com.kingroot.kinguser/com.kingroot.common.utils.system.monitor.top.TopAppMonitorAccessibilityService && settings delete secure enabled_accessibility_services && settings put secure accessibility_enabled 0"

    func log(_ level: ADBLogLevel, _ message: String, command: String? = nil) {
        logs.insert(ADBLogEntry(level: level, message: message, command: command), at: 0)
        if logs.count > 300 {
            logs = Array(logs.prefix(300))
        }
    }

    func clearLogs() {
        logs.removeAll()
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
        statusText = "Đang kết nối \(cleanHost):\(box.port)…"
        log(.info, "Bắt đầu kết nối ADB tới \(cleanHost):\(box.port) (\(box.nickname))")
        defer { isConnecting = false }

        do {
            log(.info, "Đang tải hoặc tạo khóa RSA 2048-bit trong Keychain…")
            let keyPair = try keyStore.loadOrCreate()
            log(.output, "Khóa RSA ADB sẵn sàng.")

            var builder = AdbConnection.Builder()
            _ = builder.setHost(cleanHost)
            _ = builder.setPort(box.port)
            _ = builder.setKeyPair(keyPair)
            _ = builder.setDeviceName("ADBBox-iPhone")
            let adb = try builder.build()

            log(.info, "Đang gửi bắt tay ADB (timeout 45s). Nếu là lần đầu, hãy nhấn Allow trên Android Box.")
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
            return true
        } catch {
            connection = nil
            connectedBox = nil
            statusText = "Kết nối thất bại"
            let message = Self.friendlyMessage(error)
            lastError = message
            log(.error, "Kết nối thất bại: \(message) [chi tiết: \(error.localizedDescription)]")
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
        statusText = "Chưa kết nối"
    }

    /// Runs the "Tắt tiếng Youtube đọc" shortcut:
    /// B1: connect to `targetBox` (skipped if already connected via ADB)
    /// B2: execute the accessibility disable shell command
    func runMuteYouTubeReading(targetBox: AndroidBox?) async {
        log(.info, "Kích hoạt phím tắt: Tắt tiếng Youtube đọc")
        if connectedBox == nil {
            guard let box = targetBox else {
                let msg = "Chưa kết nối ADB và chưa có IP hợp lệ để thực hiện B1 (adb connect ip)."
                lastError = msg
                log(.error, msg)
                return
            }
            log(.command, "B1: Kết nối ADB tới \(box.address)", command: "adb connect \(box.address)")
            let connected = await connect(to: box)
            guard connected else {
                log(.error, "Dừng phím tắt Tắt tiếng Youtube đọc vì B1 kết nối thất bại.")
                return
            }
        } else if let current = connectedBox {
            log(.info, "Bỏ qua B1 vì đã kết nối ADB tới \(current.address).")
        }

        log(.info, "B2: Thực thi lệnh tắt dịch vụ trợ năng Youtube đọc…")
        await execute(Self.muteYouTubeReadingCommand)
    }

    func execute(_ rawCommand: String) async {
        let command = Self.normalizedShellCommand(rawCommand)
        guard !command.isEmpty else {
            log(.warning, "Bỏ qua lệnh rỗng.")
            return
        }
        guard let connection else {
            let msg = "Hãy kết nối Android Box trước khi gửi lệnh."
            lastError = msg
            log(.error, msg, command: command)
            return
        }
        guard !isExecuting else {
            log(.warning, "Đang thực thi lệnh khác, vui lòng đợi.", command: command)
            return
        }

        isExecuting = true
        lastError = nil
        let start = Date()
        log(.command, "Gửi lệnh qua ADB shell", command: command)
        defer { isExecuting = false }

        do {
            let stream = try await connection.open(service: .shell, args: [command])
            var data = Data()
            var readLoops = 0
            while !(await stream.getIsClosed()) {
                readLoops += 1
                do {
                    let chunk = try await stream.read()
                    if chunk.isEmpty { break }
                    data.append(chunk)
                    if data.count > 2_000_000 {
                        log(.warning, "Kết quả vượt giới hạn 2 MB, tự động dừng đọc.", command: command)
                        break
                    }
                } catch {
                    if !(await stream.getIsClosed()) { throw error }
                    break
                }
            }
            try? await stream.close()

            let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
            let output = String(data: data, encoding: .utf8) ?? "(Không giải mã được dữ liệu UTF-8)"
            let displayOutput = output.isEmpty ? "(Không có dữ liệu trả về)" : output
            commandHistory.insert(
                CommandEntry(command: command, output: displayOutput, succeeded: true, durationMs: elapsedMs),
                at: 0
            )
            if commandHistory.count > 100 { commandHistory = Array(commandHistory.prefix(100)) }

            let preview = Self.singleLinePreview(displayOutput)
            log(.output, "Hoàn tất sau \(elapsedMs) ms (\(data.count) bytes, \(readLoops) gói): \(preview)", command: command)
        } catch {
            let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
            let message = Self.friendlyMessage(error)
            lastError = message
            commandHistory.insert(
                CommandEntry(command: command, output: message, succeeded: false, durationMs: elapsedMs),
                at: 0
            )
            log(.error, "Lỗi sau \(elapsedMs) ms: \(message) [chi tiết: \(error.localizedDescription)]", command: command)
        }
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

    private static func singleLinePreview(_ text: String, maxLength: Int = 120) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > maxLength else { return collapsed }
        return String(collapsed.prefix(maxLength)) + "…"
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
