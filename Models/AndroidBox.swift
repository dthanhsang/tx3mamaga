import Foundation

struct AndroidBox: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var nickname: String
    var isCustomName: Bool = false
    var host: String
    var port: UInt16 = 5555
    var lastSeen: Date = .now

    // Định danh MAC, vị trí GPS & theo dõi trạng thái làm việc
    var macAddress: String?
    var latitude: Double?
    var longitude: Double?
    var locationName: String?
    var isCompleted: Bool = false
    var completedAt: Date?
    var note: String?

    var address: String { "\(host):\(port)" }

    /// Tên hiển thị ưu tiên: tên người dùng tự sửa -> địa chỉ MAC -> IP
    var displayTitle: String {
        if isCustomName {
            let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        if let mac = macAddress?.trimmingCharacters(in: .whitespacesAndNewlines), !mac.isEmpty {
            return mac.uppercased()
        }
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? host : trimmed
    }

    var hasLocation: Bool {
        latitude != nil && longitude != nil
    }

    var coordinateText: String? {
        guard let latitude, let longitude else { return nil }
        return String(format: "%.5f, %.5f", latitude, longitude)
    }

    var mapsURL: URL? {
        guard let latitude, let longitude else { return nil }
        return URL(string: "https://maps.google.com/?q=\(latitude),\(longitude)")
    }

    enum CodingKeys: String, CodingKey {
        case id, nickname, isCustomName, host, port, lastSeen
        case macAddress, latitude, longitude, locationName
        case isCompleted, completedAt, note
    }

    init(
        id: UUID = UUID(),
        nickname: String,
        isCustomName: Bool = false,
        host: String,
        port: UInt16 = 5555,
        lastSeen: Date = .now,
        macAddress: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        locationName: String? = nil,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.nickname = nickname
        self.isCustomName = isCustomName
        self.host = host
        self.port = port
        self.lastSeen = lastSeen
        self.macAddress = macAddress
        self.latitude = latitude
        self.longitude = longitude
        self.locationName = locationName
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.note = note
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        nickname = try c.decode(String.self, forKey: .nickname)
        host = try c.decode(String.self, forKey: .host)
        port = try c.decodeIfPresent(UInt16.self, forKey: .port) ?? 5555
        lastSeen = try c.decodeIfPresent(Date.self, forKey: .lastSeen) ?? .now
        macAddress = try c.decodeIfPresent(String.self, forKey: .macAddress)
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude)
        locationName = try c.decodeIfPresent(String.self, forKey: .locationName)
        isCompleted = try c.decodeIfPresent(Bool.self, forKey: .isCompleted) ?? false
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        if let explicitCustom = try c.decodeIfPresent(Bool.self, forKey: .isCustomName) {
            isCustomName = explicitCustom
        } else {
            let autoIP = "Box \(host)"
            isCustomName = (nickname != host && nickname != autoIP && nickname != macAddress)
        }
    }
}

enum BoxServiceType: String, CaseIterable, Identifiable, Codable {
    case international = "Truyền hình quốc tế"
    case japanese = "Truyền hình nhật"
    case newhome = "Newhome"
    case sakura = "Sakura"

    var id: String { rawValue }
}

enum InstallationActionType: String, CaseIterable, Identifiable, Codable {
    case newInstall = "Lắp đặt mới"
    case retrieve = "Thu hồi box"
    case replaceFaulty = "Thay thế box lỗi"
    case switchService = "Chuyển đổi dịch vụ"

    var id: String { rawValue }
}

struct BoxInstallation: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var actionType: InstallationActionType = .newInstall
    var address: String
    var macAddress: String
    var oldMacAddress: String?
    var service: BoxServiceType
    var previousService: BoxServiceType?
    var room: String?
    var email: String?
    var note: String?
    var latitude: Double?
    var longitude: Double?
    var installedAt: Date = .now

    var hasLocation: Bool {
        latitude != nil && longitude != nil
    }

    var mapsURL: URL? {
        guard let latitude, let longitude else { return nil }
        return URL(string: "https://maps.google.com/?q=\(latitude),\(longitude)")
    }

    enum CodingKeys: String, CodingKey {
        case id, actionType, address, macAddress, oldMacAddress, service, previousService, room, email, note, latitude, longitude, installedAt
    }

    init(
        id: UUID = UUID(),
        actionType: InstallationActionType = .newInstall,
        address: String,
        macAddress: String,
        oldMacAddress: String? = nil,
        service: BoxServiceType,
        previousService: BoxServiceType? = nil,
        room: String? = nil,
        email: String? = nil,
        note: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        installedAt: Date = .now
    ) {
        self.id = id
        self.actionType = actionType
        self.address = address
        self.macAddress = macAddress
        self.oldMacAddress = oldMacAddress
        self.service = service
        self.previousService = previousService
        self.room = room
        self.email = email
        self.note = note
        self.latitude = latitude
        self.longitude = longitude
        self.installedAt = installedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        actionType = try c.decodeIfPresent(InstallationActionType.self, forKey: .actionType) ?? .newInstall
        address = try c.decode(String.self, forKey: .address)
        macAddress = try c.decode(String.self, forKey: .macAddress)
        oldMacAddress = try c.decodeIfPresent(String.self, forKey: .oldMacAddress)
        service = try c.decode(BoxServiceType.self, forKey: .service)
        previousService = try c.decodeIfPresent(BoxServiceType.self, forKey: .previousService)
        room = try c.decodeIfPresent(String.self, forKey: .room)
        email = try c.decodeIfPresent(String.self, forKey: .email)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        latitude = try c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try c.decodeIfPresent(Double.self, forKey: .longitude)
        installedAt = try c.decodeIfPresent(Date.self, forKey: .installedAt) ?? .now
    }
}

struct ADBMacro: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var command: String
}

struct InstallationHistoryEntry: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var installationId: UUID
    var timestamp: Date = .now
    var actionType: InstallationActionType
    var summary: String
    var macAddress: String
    var oldMacAddress: String?
    var service: BoxServiceType
    var previousService: BoxServiceType?
    var address: String
    var room: String?
    var note: String?
    var updatedBy: String?
}

struct BoxBackupPayload: Codable {
    var app: String = "DTS ADB"
    var version: Int = 4
    var exportedAt: Date = .now
    var boxes: [AndroidBox]
    var macros: [ADBMacro]?
    var installations: [BoxInstallation]?
    var installationHistory: [InstallationHistoryEntry]?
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
            return succeeded ? "OK (exit \(code))" : "Lỗi (exit \(code))"
        }
        return succeeded ? "Đã gửi" : "Thất bại"
    }
}

enum ADBLogLevel: String, CaseIterable {
    case info = "INFO"
    case command = "CMD"
    case output = "OUT"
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
        switch level {
        case .command:
            let cmd = (command?.isEmpty == false ? command! : message)
            return "[\(formattedTime)] C:\\> \(cmd)"
        case .output:
            return "[\(formattedTime)] \(message)"
        case .info:
            return "[\(formattedTime)] [INFO] \(message)"
        case .warning:
            return "[\(formattedTime)] [WARN] \(message)"
        case .error:
            if let command, !command.isEmpty {
                return "[\(formattedTime)] [ERR] \(command) — \(message)"
            }
            return "[\(formattedTime)] [ERR] \(message)"
        }
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}
