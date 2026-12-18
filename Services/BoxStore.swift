import Foundation
import Combine
import SwiftUI

@MainActor
final class BoxStore: ObservableObject {
    @Published private(set) var boxes: [AndroidBox] = []
    private let key = "adbbox.saved-boxes.v1"

    var completedCount: Int { boxes.filter(\.isCompleted).count }
    var locatedCount: Int { boxes.filter(\.hasLocation).count }

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([AndroidBox].self, from: data) {
            boxes = decoded
        }
    }

    func upsert(_ box: AndroidBox) {
        if let index = boxes.firstIndex(where: { $0.host == box.host && $0.port == box.port }) {
            var updated = boxes[index]
            updated.nickname = box.nickname
            updated.lastSeen = .now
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
        persist()
    }

    func updateLocation(for box: AndroidBox, latitude: Double, longitude: Double, address: String?) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id || ($0.host == box.host && $0.port == box.port) }) else { return }
        boxes[index].latitude = latitude
        boxes[index].longitude = longitude
        if let address, !address.isEmpty {
            boxes[index].locationName = address
        }
        persist()
    }

    func markCompleted(_ box: AndroidBox, note: String? = nil) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id || ($0.host == box.host && $0.port == box.port) }) else { return }
        boxes[index].isCompleted = true
        boxes[index].completedAt = .now
        if let note, !note.isEmpty {
            boxes[index].note = note
        }
        persist()
    }

    func toggleCompleted(_ box: AndroidBox) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id }) else { return }
        let newValue = !boxes[index].isCompleted
        boxes[index].isCompleted = newValue
        boxes[index].completedAt = newValue ? .now : nil
        persist()
    }

    func updateNote(_ box: AndroidBox, note: String) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id }) else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        boxes[index].note = trimmed.isEmpty ? nil : trimmed
        persist()
    }

    func rename(_ box: AndroidBox, to name: String) {
        guard let index = boxes.firstIndex(where: { $0.id == box.id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        boxes[index].nickname = trimmed
        persist()
    }

    func remove(_ box: AndroidBox) {
        boxes.removeAll { $0.id == box.id }
        persist()
    }

    // MARK: - Backup & Restore (JSON)

    func exportBackupData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let payload = BoxBackupPayload(boxes: boxes)
        return try encoder.encode(payload)
    }

    @discardableResult
    func importBackupData(_ data: Data, replaceAll: Bool) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let importedBoxes: [AndroidBox]
        if let payload = try? decoder.decode(BoxBackupPayload.self, from: data) {
            importedBoxes = payload.boxes
        } else if let plain = try? decoder.decode([AndroidBox].self, from: data) {
            importedBoxes = plain
        } else {
            let fallbackDecoder = JSONDecoder()
            if let payload = try? fallbackDecoder.decode(BoxBackupPayload.self, from: data) {
                importedBoxes = payload.boxes
            } else {
                importedBoxes = try fallbackDecoder.decode([AndroidBox].self, from: data)
            }
        }

        if replaceAll {
            boxes = importedBoxes
        } else {
            for item in importedBoxes {
                if let idx = boxes.firstIndex(where: { $0.host == item.host && $0.port == item.port }) {
                    boxes[idx] = item
                } else {
                    boxes.append(item)
                }
            }
        }
        persist()
        return importedBoxes.count
    }

    // MARK: - Export Excel (.csv UTF-8 BOM — mở trực tiếp bằng Excel tiếng Việt có dấu)

    func exportExcelCSVData() -> Data {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"

        var lines: [String] = [
            "STT,Tên gợi nhớ,IP,Cổng,Trạng thái,Ghi chú,Thời gian hoàn tất,Địa chỉ vị trí,Vĩ độ,Kinh độ,Link Google Maps"
        ]

        for (index, box) in boxes.enumerated() {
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

    private func persist() {
        guard let data = try? JSONEncoder().encode(boxes) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
