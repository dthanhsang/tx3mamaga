import Foundation
import Combine
import SwiftUI

enum ExportDateRange: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case today = "Hôm nay"
    case last7Days = "7 ngày"
    case last30Days = "30 ngày"

    var id: String { rawValue }
}

@MainActor
final class BoxStore: ObservableObject {
    @Published private(set) var boxes: [AndroidBox] = []
    @Published private(set) var macros: [ADBMacro] = []

    private let boxesKey = "adbbox.saved-boxes.v1"
    private let macrosKey = "adbbox.saved-macros.v1"

    var completedCount: Int { boxes.filter(\.isCompleted).count }
    var locatedCount: Int { boxes.filter(\.hasLocation).count }
    var macCount: Int { boxes.filter { ($0.macAddress?.isEmpty == false) }.count }

    static let defaultMacros: [ADBMacro] = [
        ADBMacro(title: "Model", command: "getprop ro.product.model"),
        ADBMacro(title: "Android", command: "getprop ro.build.version.release"),
        ADBMacro(title: "Lấy MAC", command: "cat /sys/class/net/eth0/address 2>/dev/null || cat /sys/class/net/wlan0/address 2>/dev/null"),
        ADBMacro(title: "RAM", command: "free -m"),
        ADBMacro(title: "Mở Cài đặt", command: "am start -a android.settings.SETTINGS"),
        ADBMacro(title: "Reboot", command: "reboot")
    ]

    init() {
        if let data = UserDefaults.standard.data(forKey: boxesKey),
           let decoded = try? JSONDecoder().decode([AndroidBox].self, from: data) {
            boxes = decoded
        }
        if let mData = UserDefaults.standard.data(forKey: macrosKey),
           let decodedMacros = try? JSONDecoder().decode([ADBMacro].self, from: mData),
           !decodedMacros.isEmpty {
            macros = decodedMacros
        } else {
            macros = Self.defaultMacros
        }
    }

    // MARK: - Boxes CRUD

    func upsert(_ box: AndroidBox) {
        if let index = boxes.firstIndex(where: { $0.host == box.host && $0.port == box.port }) {
            var updated = boxes[index]
            updated.nickname = box.nickname
            updated.lastSeen = .now
            if let mac = box.macAddress, !mac.isEmpty {
                updated.macAddress = mac
            }
            if let lat = box.latitude, let lon = box.longitude {
                updated.latitude = lat
                updated.longitude = lon
                if let addr = box.locationName, !addr.isEmpty {
                    updated.locationName = addr
                }
            }
            if let note = box.note, !note.isEmpty {
                updated.note = note
            }
            boxes[index] = updated
        } else {
            boxes.insert(box, at: 0)
        }
        persistBoxes()
    }

    func updateMAC(for box: AndroidBox, mac: String) {
        let trimmed = mac.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { return }
        guard let index = boxes.firstIndex(where: { $0.id == box.id || ($0.host == box.host && $0.port == box.port) }) else { return }
        boxes[index].macAddress = trimmed
        persistBoxes()
    }

    func updateLocation(for box: AndroidBox, latitude: Double, longitude: Double, address: String?) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id || ($0.host == box.host && $0.port == box.port) }) else { return }
        boxes[index].latitude = latitude
        boxes[index].longitude = longitude
        if let address, !address.isEmpty {
            boxes[index].locationName = address
        }
        persistBoxes()
    }

    func markCompleted(_ box: AndroidBox, note: String? = nil) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id || ($0.host == box.host && $0.port == box.port) }) else { return }
        boxes[index].isCompleted = true
        boxes[index].completedAt = .now
        if let note, !note.isEmpty {
            boxes[index].note = note
        }
        persistBoxes()
    }

    func toggleCompleted(_ box: AndroidBox) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id }) else { return }
        let newValue = !boxes[index].isCompleted
        boxes[index].isCompleted = newValue
        boxes[index].completedAt = newValue ? .now : nil
        persistBoxes()
    }

    func updateNote(_ box: AndroidBox, note: String) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id }) else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        boxes[index].note = trimmed.isEmpty ? nil : trimmed
        persistBoxes()
    }

    func rename(_ box: AndroidBox, to name: String) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        boxes[index].nickname = trimmed
        persistBoxes()
    }

    func remove(_ box: AndroidBox) {
        boxes.removeAll { $0.id == box.id }
        persistBoxes()
    }

    // MARK: - Macros CRUD

    func addMacro(title: String, command: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !c.isEmpty else { return }
        macros.append(ADBMacro(title: t, command: c))
        persistMacros()
    }

    func removeMacro(_ macro: ADBMacro) {
        macros.removeAll { $0.id == macro.id }
        persistMacros()
    }

    // MARK: - Date Filtering

    func boxes(in range: ExportDateRange) -> [AndroidBox] {
        let now = Date()
        let cal = Calendar.current
        switch range {
        case .all:
            return boxes
        case .today:
            return boxes.filter { cal.isDateInToday($0.completedAt ?? $0.lastSeen) }
        case .last7Days:
            guard let cutoff = cal.date(byAdding: .day, value: -7, to: now) else { return boxes }
            return boxes.filter { ($0.completedAt ?? $0.lastSeen) >= cutoff }
        case .last30Days:
            guard let cutoff = cal.date(byAdding: .day, value: -30, to: now) else { return boxes }
            return boxes.filter { ($0.completedAt ?? $0.lastSeen) >= cutoff }
        }
    }

    // MARK: - Backup & Restore (JSON)

    func exportBackupData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let payload = BoxBackupPayload(boxes: boxes, macros: macros)
        return try encoder.encode(payload)
    }

    @discardableResult
    func importBackupData(_ data: Data, replaceAll: Bool) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let importedBoxes: [AndroidBox]
        var importedMacros: [ADBMacro]?

        if let payload = try? decoder.decode(BoxBackupPayload.self, from: data) {
            importedBoxes = payload.boxes
            importedMacros = payload.macros
        } else if let plain = try? decoder.decode([AndroidBox].self, from: data) {
            importedBoxes = plain
        } else {
            let fallbackDecoder = JSONDecoder()
            if let payload = try? fallbackDecoder.decode(BoxBackupPayload.self, from: data) {
                importedBoxes = payload.boxes
                importedMacros = payload.macros
            } else {
                importedBoxes = try fallbackDecoder.decode([AndroidBox].self, from: data)
            }
        }

        if replaceAll {
            boxes = importedBoxes
            if let importedMacros, !importedMacros.isEmpty {
                macros = importedMacros
                persistMacros()
            }
        } else {
            for item in importedBoxes {
                if let idx = boxes.firstIndex(where: { $0.host == item.host && $0.port == item.port }) {
                    boxes[idx] = item
                } else {
                    boxes.append(item)
                }
            }
            if let importedMacros {
                for m in importedMacros where !macros.contains(where: { $0.command == m.command && $0.title == m.title }) {
                    macros.append(m)
                }
                persistMacros()
            }
        }
        persistBoxes()
        return importedBoxes.count
    }

    // MARK: - Export Excel (.csv UTF-8 BOM — mở trực tiếp bằng Excel tiếng Việt có dấu)

    func exportExcelCSVData(range: ExportDateRange = .all) -> Data {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        let list = boxes(in: range)

        var lines: [String] = [
            "STT,Tên gợi nhớ,IP,Cổng,Địa chỉ MAC,Trạng thái,Ghi chú,Thời gian hoàn tất,Địa chỉ vị trí,Vĩ độ,Kinh độ,Link Google Maps"
        ]

        for (index, box) in list.enumerated() {
            let status = box.isCompleted ? "Đã làm xong" : "Chưa làm"
            let completedStr = box.completedAt.map { formatter.string(from: $0) } ?? ""
            let latStr = box.latitude.map { String(format: "%.6f", $0) } ?? ""
            let lonStr = box.longitude.map { String(format: "%.6f", $0) } ?? ""
            let mapStr = box.mapsURL?.absoluteString ?? ""

            let row: [String] = [
                String(index + 1),
                box.nickname,
                box.host,
                String(box.port),
                box.macAddress ?? "",
                status,
                box.note ?? "",
                completedStr,
                box.locationName ?? "",
                latStr,
                lonStr,
                mapStr
            ].map(Self.csvEscape)

            lines.append(row.joined(separator: ","))
        }

        let bom = "\u{FEFF}"
        let content = bom + lines.joined(separator: "\r\n")
        return Data(content.utf8)
    }

    private static func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    private func persistBoxes() {
        guard let data = try? JSONEncoder().encode(boxes) else { return }
        UserDefaults.standard.set(data, forKey: boxesKey)
    }

    private func persistMacros() {
        guard let data = try? JSONEncoder().encode(macros) else { return }
        UserDefaults.standard.set(data, forKey: macrosKey)
    }
}
