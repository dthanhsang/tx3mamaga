import Foundation

struct AndroidBox: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var nickname: String
    var host: String
    var port: UInt16 = 5555
    var lastSeen: Date = .now

    var address: String { "\(host):\(port)" }
}

struct CommandEntry: Identifiable {
    let id = UUID()
    let command: String
    let output: String
    let date = Date()
    let succeeded: Bool
    let exitCode: Int?
    let durationMs: Int

    var statusLabel: String {
        if let code = exitCode {
            return succeeded ? "Thành công (exit \(code))" : "Thất bại (exit \(code))"
        }
        return succeeded ? "Đã gửi (không rõ exit)" : "Thất bại"
    }
}

enum YouTubeMuteStatus: Equatable {
    case unknown
    case checking
    case muted(detail: String)
    case active(detail: String)
    case failed(detail: String)
}

enum ADBLogLevel: String, CaseIterable {
    case info = "INFO"
    case command = "CMD"
    case output = "BOX"
    case warning = "WARN"
    case error = "ERR"
}

struct ADBLogEntry: Identifiable {
    let id = UUID()
    let timestamp = Date()
    let level: ADBLogLevel
    let message: String
    let command: String?

    init(level: ADBLogLevel, message: String, command: String? = nil) {
        self.level = level
        self.message = message
        self.command = command
    }

    var formattedTime: String {
        Self.formatter.string(from: timestamp)
    }

    var formattedLine: String {
        if let command, !command.isEmpty {
            return "[\(formattedTime)] [\(level.rawValue)] $ \(command) — \(message)"
        }
        return "[\(formattedTime)] [\(level.rawValue)] \(message)"
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}
