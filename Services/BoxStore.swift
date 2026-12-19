import Foundation
import Combine
import SwiftUI

enum ExportDateRange: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case today = "Hôm nay"
    case last7Days = "7 ngày"
    case last30Days = "30 ngày"
    case last90Days = "90 ngày"
    case last1Year = "1 năm"
    case custom = "Tuỳ chỉnh"

    var id: String { rawValue }
}

@MainActor
final class BoxStore: ObservableObject {
    @Published private(set) var boxes: [AndroidBox] = []
    @Published private(set) var macros: [ADBMacro] = []
    @Published private(set) var installations: [BoxInstallation] = []
    @Published private(set) var installationHistory: [InstallationHistoryEntry] = []
    var currentActorName: String = "Kỹ thuật viên"

    private let boxesKey = "adbbox.saved-boxes.v1"
    private let macrosKey = "adbbox.saved-macros.v1"
    private let installationsKey = "adbbox.saved-installations.v1"
    private let installationHistoryKey = "adbbox.installation-history.v1"

    private var localMirrorURL: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("adbbox-local-store.json")
    }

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
        loadAll()
    }

    private func loadAll() {
        // Ưu tiên nạp từ UserDefaults; nếu trống sẽ phục hồi từ bản sao lưu nội bộ trong Documents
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
        if let iData = UserDefaults.standard.data(forKey: installationsKey),
           let decodedInst = try? JSONDecoder().decode([BoxInstallation].self, from: iData) {
            installations = decodedInst
        }

        // Khôi phục dự phòng từ file nội bộ trong Documents nếu UserDefaults bị trống
        if let url = localMirrorURL,
           let data = try? Data(contentsOf: url),
           let mirror = try? JSONDecoder().decode(BoxBackupPayload.self, from: data) {
            if boxes.isEmpty && !mirror.boxes.isEmpty {
                boxes = mirror.boxes
                persistBoxesToDefaults()
            }
            if installations.isEmpty, let inst = mirror.installations, !inst.isEmpty {
                installations = inst
                persistInstallationsToDefaults()
            }
            if macros.isEmpty, let m = mirror.macros, !m.isEmpty {
                macros = m
                persistMacrosToDefaults()
            }
        }
        if let data = UserDefaults.standard.data(forKey: installationHistoryKey),
           let decoded = try? JSONDecoder().decode([InstallationHistoryEntry].self, from: data) {
            installationHistory = decoded
        } else if let url = localMirrorURL,
                  let data = try? Data(contentsOf: url),
                  let mirror = try? JSONDecoder().decode(BoxBackupPayload.self, from: data),
                  let hist = mirror.installationHistory, !hist.isEmpty {
            installationHistory = hist
            persistHistoryToDefaults()
        }
    }

    // MARK: - Matching helpers (ưu tiên MAC để không bị mất Box cũ khi đổi mạng Wi-Fi!)

    private static func normalizedMAC(_ mac: String?) -> String? {
        guard let mac else { return nil }
        let trimmed = mac.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return trimmed.isEmpty ? nil : trimmed
    }

    private func findBoxIndex(matching box: AndroidBox) -> Int? {
        if let idx = boxes.firstIndex(where: { $0.id == box.id }) {
            return idx
        }
        if let mac = Self.normalizedMAC(box.macAddress),
           let idx = boxes.firstIndex(where: { Self.normalizedMAC($0.macAddress) == mac }) {
            return idx
        }
        // Chỉ khớp theo IP:Port nếu không xung đột MAC với Box cũ (tránh đè Box khi sang mạng khác)
        let incomingMAC = Self.normalizedMAC(box.macAddress)
        return boxes.firstIndex { existing in
            guard existing.host == box.host && existing.port == box.port else { return false }
            let existingMAC = Self.normalizedMAC(existing.macAddress)
            if let existingMAC, let incomingMAC, existingMAC != incomingMAC {
                return false
            }
            return true
        }
    }

    // MARK: - Boxes CRUD

    @discardableResult
    func upsert(_ box: AndroidBox) -> AndroidBox {
        let normalizedIncomingMAC = Self.normalizedMAC(box.macAddress)
        if let index = findBoxIndex(matching: box) {
            var updated = boxes[index]
            updated.host = box.host
            updated.port = box.port
            updated.lastSeen = .now

            if let mac = normalizedIncomingMAC {
                updated.macAddress = mac
            }

            // TUYỆT ĐỐI giữ nguyên tên người dùng đã chỉnh sửa!
            if box.isCustomName {
                let trimmed = box.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    updated.nickname = trimmed
                    updated.isCustomName = true
                }
            } else if !updated.isCustomName {
                if let mac = Self.normalizedMAC(updated.macAddress) {
                    updated.nickname = mac
                } else {
                    updated.nickname = box.host
                }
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
            persistBoxes()
            return updated
        } else {
            var fresh = box
            fresh.macAddress = normalizedIncomingMAC
            if !fresh.isCustomName {
                fresh.nickname = normalizedIncomingMAC ?? fresh.host
            }
            boxes.insert(fresh, at: 0)
            persistBoxes()
            return fresh
        }
    }

    /// Cập nhật địa chỉ MAC sau khi kết nối ADB. Nếu đã có Box cũ mang cùng MAC (ở mạng cũ)
    /// thì gộp thông tin IP/GPS/thời gian vào Box đó và giữ nguyên tên/trạng thái đã lưu!
    func updateMAC(for box: AndroidBox, mac: String) {
        guard let trimmed = Self.normalizedMAC(mac) else { return }

        // Kiểm tra xem đã có Box nào khác trong máy mang cùng MAC này chưa (đổi mạng/đổi IP)
        if let existingMACIdx = boxes.firstIndex(where: { Self.normalizedMAC($0.macAddress) == trimmed }) {
            let tempIdx = boxes.firstIndex(where: { $0.id == box.id })
            if let tempIdx, tempIdx != existingMACIdx {
                let tempBox = boxes[tempIdx]
                var merged = boxes[existingMACIdx]
                merged.host = tempBox.host
                merged.port = tempBox.port
                merged.lastSeen = .now
                merged.macAddress = trimmed
                if !merged.isCustomName {
                    merged.nickname = trimmed
                }
                if let lat = tempBox.latitude, let lon = tempBox.longitude {
                    merged.latitude = lat
                    merged.longitude = lon
                    if let addr = tempBox.locationName, !addr.isEmpty {
                        merged.locationName = addr
                    }
                }
                if tempBox.isCompleted && !merged.isCompleted {
                    merged.isCompleted = true
                    merged.completedAt = tempBox.completedAt ?? .now
                }
                boxes[existingMACIdx] = merged
                // Chỉ xóa bản tạm nếu bản tạm chưa từng có MAC khác và chưa có tên tuỳ chỉnh riêng
                if boxes[tempIdx].macAddress == nil && !boxes[tempIdx].isCustomName {
                    boxes.remove(at: tempIdx)
                }
                persistBoxes()
                return
            } else {
                boxes[existingMACIdx].macAddress = trimmed
                if !boxes[existingMACIdx].isCustomName {
                    boxes[existingMACIdx].nickname = trimmed
                }
                persistBoxes()
                return
            }
        }

        // Chưa có Box nào mang MAC này -> cập nhật cho Box hiện tại
        guard let index = findBoxIndex(matching: box) else { return }
        // Nếu Box ở index đang mang một MAC KHÁC -> tạo bản ghi mới để KHÔNG ghi đè Box của mạng cũ!
        if let currentMAC = Self.normalizedMAC(boxes[index].macAddress), currentMAC != trimmed {
            var newBox = box
            newBox.id = UUID()
            newBox.macAddress = trimmed
            if !newBox.isCustomName {
                newBox.nickname = trimmed
            }
            newBox.lastSeen = .now
            boxes.insert(newBox, at: 0)
            persistBoxes()
            return
        }

        boxes[index].macAddress = trimmed
        if !boxes[index].isCustomName {
            boxes[index].nickname = trimmed
        }
        persistBoxes()
    }

    func updateLocation(for box: AndroidBox, latitude: Double, longitude: Double, address: String?) {
        guard let index = findBoxIndex(matching: box) else { return }
        boxes[index].latitude = latitude
        boxes[index].longitude = longitude
        if let address, !address.isEmpty {
            boxes[index].locationName = address
        }
        persistBoxes()
    }

    func markCompleted(_ box: AndroidBox, note: String? = nil) {
        guard let index = findBoxIndex(matching: box) else { return }
        boxes[index].isCompleted = true
        boxes[index].completedAt = .now
        if let note, !note.isEmpty {
            boxes[index].note = note
        }
        persistBoxes()
    }

    func toggleCompleted(_ box: AndroidBox) {
        guard let index = findBoxIndex(matching: box) else { return }
        let newValue = !boxes[index].isCompleted
        boxes[index].isCompleted = newValue
        boxes[index].completedAt = newValue ? .now : nil
        persistBoxes()
    }

    func updateNote(_ box: AndroidBox, note: String) {
        guard let index = findBoxIndex(matching: box) else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        boxes[index].note = trimmed.isEmpty ? nil : trimmed
        persistBoxes()
    }

    func rename(_ box: AndroidBox, to name: String) {
        guard let index = findBoxIndex(matching: box) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        boxes[index].nickname = trimmed
        boxes[index].isCustomName = true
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

    // MARK: - Installations CRUD (Lắp đặt Box)

    func addInstallation(_ item: BoxInstallation) {
        var clean = item
        clean.macAddress = clean.macAddress.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        clean.address = clean.address.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.room = clean.room?.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.room?.isEmpty == true { clean.room = nil }
        clean.email = clean.email?.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.email?.isEmpty == true { clean.email = nil }
        clean.note = clean.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.note?.isEmpty == true { clean.note = nil }
        installations.insert(clean, at: 0)
        appendHistory(
            for: clean,
            actionType: clean.actionType,
            summary: "Lắp đặt mới • \(clean.service.rawValue)"
        )
        persistInstallations()
    }

    func updateInstallation(_ item: BoxInstallation) {
        guard let idx = installations.firstIndex(where: { $0.id == item.id }) else { return }
        var clean = item
        clean.macAddress = clean.macAddress.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        clean.address = clean.address.trimmingCharacters(in: .whitespacesAndNewlines)
        clean.room = clean.room?.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.room?.isEmpty == true { clean.room = nil }
        clean.email = clean.email?.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.email?.isEmpty == true { clean.email = nil }
        clean.note = clean.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.note?.isEmpty == true { clean.note = nil }
        let previous = installations[idx]
        installations[idx] = clean

        let summary: String
        switch clean.actionType {
        case .replaceFaulty:
            summary = "Đổi MAC: \(previous.macAddress) → \(clean.macAddress)"
        case .switchService:
            summary = "Đổi dịch vụ: \(previous.service.rawValue) → \(clean.service.rawValue)"
        case .retrieve:
            summary = "Thu hồi box (trước đó: \(previous.service.rawValue))"
        case .newInstall:
            summary = "Cập nhật thông tin (\(clean.service.rawValue))"
        }
        appendHistory(
            for: clean,
            actionType: clean.actionType,
            summary: summary,
            overrideOldMAC: clean.oldMacAddress ?? (previous.macAddress != clean.macAddress ? previous.macAddress : nil),
            overridePrevService: clean.previousService ?? (previous.service != clean.service ? previous.service : nil)
        )
        persistInstallations()
    }

    private func appendHistory(
        for item: BoxInstallation,
        actionType: InstallationActionType,
        summary: String,
        overrideOldMAC: String? = nil,
        overridePrevService: BoxServiceType? = nil
    ) {
        let entry = InstallationHistoryEntry(
            installationId: item.id,
            timestamp: .now,
            actionType: actionType,
            summary: summary,
            macAddress: item.macAddress,
            oldMacAddress: overrideOldMAC,
            service: item.service,
            previousService: overridePrevService,
            address: item.address,
            room: item.room,
            note: item.note,
            updatedBy: currentActorName
        )
        installationHistory.insert(entry, at: 0)
        persistHistoryToDefaults()
    }

    func removeInstallation(_ item: BoxInstallation) {
        installations.removeAll { $0.id == item.id }
        persistInstallations()
    }

    func mergeFromCloud(installations remoteInst: [BoxInstallation], history remoteHist: [InstallationHistoryEntry]) {
        var instMap = Dictionary(uniqueKeysWithValues: installations.map { ($0.id, $0) })
        for r in remoteInst {
            if let existing = instMap[r.id] {
                if r.installedAt >= existing.installedAt {
                    instMap[r.id] = r
                }
            } else {
                instMap[r.id] = r
            }
        }
        installations = instMap.values.sorted { $0.installedAt > $1.installedAt }

        var histMap = Dictionary(uniqueKeysWithValues: installationHistory.map { ($0.id, $0) })
        for h in remoteHist {
            histMap[h.id] = h
        }
        installationHistory = histMap.values.sorted { $0.timestamp > $1.timestamp }
        persistHistoryToDefaults()
        persistInstallations()
    }

    func history(in range: ExportDateRange, customStart: Date? = nil, customEnd: Date? = nil) -> [InstallationHistoryEntry] {
        let now = Date()
        let cal = Calendar.current
        switch range {
        case .all:
            return installationHistory
        case .today:
            return installationHistory.filter { cal.isDateInToday($0.timestamp) }
        case .last7Days:
            guard let cutoff = cal.date(byAdding: .day, value: -7, to: now) else { return installationHistory }
            return installationHistory.filter { $0.timestamp >= cutoff }
        case .last30Days:
            guard let cutoff = cal.date(byAdding: .day, value: -30, to: now) else { return installationHistory }
            return installationHistory.filter { $0.timestamp >= cutoff }
        case .last90Days:
            guard let cutoff = cal.date(byAdding: .day, value: -90, to: now) else { return installationHistory }
            return installationHistory.filter { $0.timestamp >= cutoff }
        case .last1Year:
            guard let cutoff = cal.date(byAdding: .year, value: -1, to: now) else { return installationHistory }
            return installationHistory.filter { $0.timestamp >= cutoff }
        case .custom:
            let start = customStart.map { cal.startOfDay(for: $0) } ?? .distantPast
            let endBase = customEnd.map { cal.startOfDay(for: $0) } ?? now
            let end = cal.date(byAdding: DateComponents(day: 1, second: -1), to: endBase) ?? endBase
            return installationHistory.filter { $0.timestamp >= start && $0.timestamp <= end }
        }
    }

    // MARK: - Date Filtering

    func boxes(in range: ExportDateRange, customStart: Date? = nil, customEnd: Date? = nil) -> [AndroidBox] {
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
        case .last90Days:
            guard let cutoff = cal.date(byAdding: .day, value: -90, to: now) else { return boxes }
            return boxes.filter { ($0.completedAt ?? $0.lastSeen) >= cutoff }
        case .last1Year:
            guard let cutoff = cal.date(byAdding: .year, value: -1, to: now) else { return boxes }
            return boxes.filter { ($0.completedAt ?? $0.lastSeen) >= cutoff }
        case .custom:
            let start = customStart.map { cal.startOfDay(for: $0) } ?? .distantPast
            let endBase = customEnd.map { cal.startOfDay(for: $0) } ?? now
            let end = cal.date(byAdding: DateComponents(day: 1, second: -1), to: endBase) ?? endBase
            return boxes.filter {
                let d = $0.completedAt ?? $0.lastSeen
                return d >= start && d <= end
            }
        }
    }

    func installations(in range: ExportDateRange, customStart: Date? = nil, customEnd: Date? = nil) -> [BoxInstallation] {
        let now = Date()
        let cal = Calendar.current
        switch range {
        case .all:
            return installations
        case .today:
            return installations.filter { cal.isDateInToday($0.installedAt) }
        case .last7Days:
            guard let cutoff = cal.date(byAdding: .day, value: -7, to: now) else { return installations }
            return installations.filter { $0.installedAt >= cutoff }
        case .last30Days:
            guard let cutoff = cal.date(byAdding: .day, value: -30, to: now) else { return installations }
            return installations.filter { $0.installedAt >= cutoff }
        case .last90Days:
            guard let cutoff = cal.date(byAdding: .day, value: -90, to: now) else { return installations }
            return installations.filter { $0.installedAt >= cutoff }
        case .last1Year:
            guard let cutoff = cal.date(byAdding: .year, value: -1, to: now) else { return installations }
            return installations.filter { $0.installedAt >= cutoff }
        case .custom:
            let start = customStart.map { cal.startOfDay(for: $0) } ?? .distantPast
            let endBase = customEnd.map { cal.startOfDay(for: $0) } ?? now
            let end = cal.date(byAdding: DateComponents(day: 1, second: -1), to: endBase) ?? endBase
            return installations.filter { $0.installedAt >= start && $0.installedAt <= end }
        }
    }

    // MARK: - Backup & Restore (JSON)

    func exportBackupData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let payload = BoxBackupPayload(boxes: boxes, macros: macros, installations: installations, installationHistory: installationHistory)
        return try encoder.encode(payload)
    }

    @discardableResult
    func importBackupData(_ data: Data, replaceAll: Bool) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let importedBoxes: [AndroidBox]
        var importedMacros: [ADBMacro]?
        var importedInstallations: [BoxInstallation]?

        if let payload = try? decoder.decode(BoxBackupPayload.self, from: data) {
            importedBoxes = payload.boxes
            importedMacros = payload.macros
            importedInstallations = payload.installations
        } else if let plain = try? decoder.decode([AndroidBox].self, from: data) {
            importedBoxes = plain
        } else {
            let fallbackDecoder = JSONDecoder()
            if let payload = try? fallbackDecoder.decode(BoxBackupPayload.self, from: data) {
                importedBoxes = payload.boxes
                importedMacros = payload.macros
                importedInstallations = payload.installations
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
            if let importedInstallations {
                installations = importedInstallations
                persistInstallations()
            }
        } else {
            for item in importedBoxes {
                if let idx = findBoxIndex(matching: item) {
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
            if let importedInstallations {
                for inst in importedInstallations where !installations.contains(where: { $0.id == inst.id }) {
                    installations.append(inst)
                }
                persistInstallations()
            }
        }
        persistBoxes()
        return importedBoxes.count
    }

    // MARK: - Export Excel ADB (.csv UTF-8 BOM)

    func exportExcelCSVData(range: ExportDateRange = .all) -> Data {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        let list = boxes(in: range)

        var lines: [String] = [
            "STT,Tên hiển thị,IP,Cổng,Địa chỉ MAC,Trạng thái,Ghi chú,Thời gian hoàn tất,Địa chỉ vị trí,Vĩ độ,Kinh độ,Link Google Maps"
        ]

        for (index, box) in list.enumerated() {
            let status = box.isCompleted ? "Đã làm xong" : "Chưa làm"
            let completedStr = box.completedAt.map { formatter.string(from: $0) } ?? ""
            let latStr = box.latitude.map { String(format: "%.6f", $0) } ?? ""
            let lonStr = box.longitude.map { String(format: "%.6f", $0) } ?? ""
            let mapStr = box.mapsURL?.absoluteString ?? ""

            let row: [String] = [
                String(index + 1),
                box.displayTitle,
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

    // MARK: - Export Excel Lắp đặt Box (.csv UTF-8 BOM — tách riêng với báo cáo ADB)

    func exportInstallationsExcelCSVData(range: ExportDateRange = .all) -> Data {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        let list = installations(in: range)

        var lines: [String] = [
            "STT,Địa chỉ lắp đặt,Phòng,Địa chỉ MAC,Dịch vụ chạy,Email,Ghi chú,Thời gian lắp đặt,Vĩ độ,Kinh độ,Link Google Maps"
        ]

        for (index, item) in list.enumerated() {
            let latStr = item.latitude.map { String(format: "%.6f", $0) } ?? ""
            let lonStr = item.longitude.map { String(format: "%.6f", $0) } ?? ""
            let mapStr = item.mapsURL?.absoluteString ?? ""

            let row: [String] = [
                String(index + 1),
                item.address,
                item.room ?? "",
                item.macAddress,
                item.service.rawValue,
                item.email ?? "",
                item.note ?? "",
                formatter.string(from: item.installedAt),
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

    // MARK: - Export Excel thật (.xlsx OpenXML có tô màu, canh cột, AutoFilter)

    func exportExcelXLSXData(range: ExportDateRange = .all, customStart: Date? = nil, customEnd: Date? = nil) -> Data {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        let list = boxes(in: range, customStart: customStart, customEnd: customEnd)

        let headers = [
            "STT", "Tên hiển thị", "IP", "Cổng", "Địa chỉ MAC", "Trạng thái",
            "Ghi chú", "Thời gian hoàn tất", "Địa chỉ vị trí", "Vĩ độ", "Kinh độ", "Link Google Maps"
        ]
        let widths: [Double] = [6, 22, 16, 8, 20, 16, 24, 18, 34, 12, 12, 34]

        let rows: [[XLSXExporter.Cell]] = list.enumerated().map { index, box in
            let status = box.isCompleted ? "Đã làm xong" : "Chưa làm"
            let statusStyle = box.isCompleted ? 2 : 3
            let completedStr = box.completedAt.map { formatter.string(from: $0) } ?? ""
            let latStr = box.latitude.map { String(format: "%.6f", $0) } ?? ""
            let lonStr = box.longitude.map { String(format: "%.6f", $0) } ?? ""
            let mapStr = box.mapsURL?.absoluteString ?? ""

            return [
                XLSXExporter.Cell(String(index + 1)),
                XLSXExporter.Cell(box.displayTitle),
                XLSXExporter.Cell(box.host),
                XLSXExporter.Cell(String(box.port)),
                XLSXExporter.Cell(box.macAddress ?? ""),
                XLSXExporter.Cell(status, style: statusStyle),
                XLSXExporter.Cell(box.note ?? ""),
                XLSXExporter.Cell(completedStr),
                XLSXExporter.Cell(box.locationName ?? ""),
                XLSXExporter.Cell(latStr),
                XLSXExporter.Cell(lonStr),
                XLSXExporter.Cell(mapStr)
            ]
        }

        return XLSXExporter.buildWorkbook(sheetName: "BaoCao ADB", headers: headers, rows: rows, columnWidths: widths)
    }

    func findDuplicateInstallations(for mac: String) -> [BoxInstallation] {
        let normalized = mac.uppercased().filter { $0.isLetter || $0.isNumber }
        guard normalized.count >= 6 else { return [] }
        return installations.filter { item in
            let existingNorm = item.macAddress.uppercased().filter { $0.isLetter || $0.isNumber }
            let oldNorm = (item.oldMacAddress ?? "").uppercased().filter { $0.isLetter || $0.isNumber }
            return existingNorm == normalized || (!oldNorm.isEmpty && oldNorm == normalized)
        }
    }

    private func buildADBSheet(range: ExportDateRange, customStart: Date?, customEnd: Date?) -> XLSXExporter.SheetSpec {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        let list = boxes(in: range, customStart: customStart, customEnd: customEnd)

        let headers = [
            "STT", "Tên hiển thị", "IP", "Cổng", "Địa chỉ MAC", "Trạng thái",
            "Ghi chú", "Thời gian hoàn tất", "Địa chỉ vị trí", "Vĩ độ", "Kinh độ", "Link Google Maps"
        ]
        let widths: [Double] = [6, 22, 16, 8, 20, 16, 24, 18, 34, 12, 12, 34]

        let rows: [[XLSXExporter.Cell]] = list.enumerated().map { index, box in
            let status = box.isCompleted ? "Đã làm xong" : "Chưa làm"
            let statusStyle = box.isCompleted ? 2 : 3
            return [
                XLSXExporter.Cell(String(index + 1)),
                XLSXExporter.Cell(box.displayTitle),
                XLSXExporter.Cell(box.host),
                XLSXExporter.Cell(String(box.port)),
                XLSXExporter.Cell(box.macAddress ?? ""),
                XLSXExporter.Cell(status, style: statusStyle),
                XLSXExporter.Cell(box.note ?? ""),
                XLSXExporter.Cell(box.completedAt.map { formatter.string(from: $0) } ?? ""),
                XLSXExporter.Cell(box.locationName ?? ""),
                XLSXExporter.Cell(box.latitude.map { String(format: "%.6f", $0) } ?? ""),
                XLSXExporter.Cell(box.longitude.map { String(format: "%.6f", $0) } ?? ""),
                XLSXExporter.Cell(box.mapsURL?.absoluteString ?? "")
            ]
        }
        return XLSXExporter.SheetSpec(name: "BaoCao ADB", headers: headers, rows: rows, columnWidths: widths)
    }

    private func buildInstallSheet(range: ExportDateRange, customStart: Date?, customEnd: Date?) -> XLSXExporter.SheetSpec {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        let list = installations(in: range, customStart: customStart, customEnd: customEnd)

        let headers = [
            "STT", "Loại tác vụ", "Địa chỉ lắp đặt", "Phòng", "Địa chỉ MAC", "MAC cũ / DV cũ",
            "Dịch vụ chạy", "Email", "Ghi chú", "Thời gian", "Vĩ độ", "Kinh độ", "Link Google Maps"
        ]
        let widths: [Double] = [6, 20, 34, 12, 20, 22, 22, 24, 24, 18, 12, 12, 34]

        let rows: [[XLSXExporter.Cell]] = list.enumerated().map { index, item in
            let prevDetail: String
            switch item.actionType {
            case .replaceFaulty:
                prevDetail = item.oldMacAddress ?? ""
            case .switchService:
                prevDetail = item.previousService?.rawValue ?? ""
            default:
                prevDetail = ""
            }
            let actionStyle: Int = item.actionType == .newInstall ? 2 : (item.actionType == .retrieve ? 3 : 4)
            return [
                XLSXExporter.Cell(String(index + 1)),
                XLSXExporter.Cell(item.actionType.rawValue, style: actionStyle),
                XLSXExporter.Cell(item.address),
                XLSXExporter.Cell(item.room ?? ""),
                XLSXExporter.Cell(item.macAddress),
                XLSXExporter.Cell(prevDetail),
                XLSXExporter.Cell(item.service.rawValue, style: 4),
                XLSXExporter.Cell(item.email ?? ""),
                XLSXExporter.Cell(item.note ?? ""),
                XLSXExporter.Cell(formatter.string(from: item.installedAt)),
                XLSXExporter.Cell(item.latitude.map { String(format: "%.6f", $0) } ?? ""),
                XLSXExporter.Cell(item.longitude.map { String(format: "%.6f", $0) } ?? ""),
                XLSXExporter.Cell(item.mapsURL?.absoluteString ?? "")
            ]
        }
        return XLSXExporter.SheetSpec(name: "BaoCao LapDat", headers: headers, rows: rows, columnWidths: widths)
    }

    private func buildHistorySheet(range: ExportDateRange, customStart: Date?, customEnd: Date?) -> XLSXExporter.SheetSpec {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        let list = history(in: range, customStart: customStart, customEnd: customEnd)
        let headers = ["STT", "Thời gian", "Loại tác vụ", "Chi tiết thay đổi", "MAC hiện tại", "MAC cũ", "Dịch vụ hiện tại", "Dịch vụ cũ", "Địa chỉ", "Phòng", "Ghi chú", "Người thao tác"]
        let rows: [[XLSXExporter.Cell]] = list.enumerated().map { idx, h in
            let style = h.actionType == .newInstall ? 2 : (h.actionType == .retrieve ? 3 : 4)
            return [
                XLSXExporter.Cell("\(idx + 1)"),
                XLSXExporter.Cell(formatter.string(from: h.timestamp)),
                XLSXExporter.Cell(h.actionType.rawValue, style: style),
                XLSXExporter.Cell(h.summary),
                XLSXExporter.Cell(h.macAddress),
                XLSXExporter.Cell(h.oldMacAddress ?? ""),
                XLSXExporter.Cell(h.service.rawValue),
                XLSXExporter.Cell(h.previousService?.rawValue ?? ""),
                XLSXExporter.Cell(h.address),
                XLSXExporter.Cell(h.room ?? ""),
                XLSXExporter.Cell(h.note ?? ""),
                XLSXExporter.Cell(h.updatedBy ?? "")
            ]
        }
        let widths: [Double] = [6, 18, 18, 30, 20, 20, 20, 20, 34, 10, 26, 18]
        return XLSXExporter.SheetSpec(name: "NhatKy ThayDoi", headers: headers, rows: rows, columnWidths: widths)
    }

    func exportInstallationsExcelXLSXData(range: ExportDateRange = .all, customStart: Date? = nil, customEnd: Date? = nil) -> Data {
        XLSXExporter.buildMultiSheetWorkbook(sheets: [
            buildInstallSheet(range: range, customStart: customStart, customEnd: customEnd),
            buildHistorySheet(range: range, customStart: customStart, customEnd: customEnd)
        ])
    }

    func exportCombinedWorkbookXLSXData(range: ExportDateRange = .all, customStart: Date? = nil, customEnd: Date? = nil) -> Data {
        let adbList = boxes(in: range, customStart: customStart, customEnd: customEnd)
        let instList = installations(in: range, customStart: customStart, customEnd: customEnd)

        var statsRows: [[XLSXExporter.Cell]] = [
            [XLSXExporter.Cell("Khoảng thời gian"), XLSXExporter.Cell(range.rawValue, style: 4)],
            [XLSXExporter.Cell("Tổng Box ADB"), XLSXExporter.Cell(String(adbList.count))],
            [XLSXExporter.Cell("Box ADB đã làm xong"), XLSXExporter.Cell(String(adbList.filter(\.isCompleted).count), style: 2)],
            [XLSXExporter.Cell("Box ADB chưa làm"), XLSXExporter.Cell(String(adbList.filter { !$0.isCompleted }.count), style: 3)],
            [XLSXExporter.Cell("Box ADB có tọa độ GPS"), XLSXExporter.Cell(String(adbList.filter(\.hasLocation).count))],
            [XLSXExporter.Cell("Tổng bản ghi Lắp đặt / Bảo trì"), XLSXExporter.Cell(String(instList.count), style: 4)]
        ]
        for action in InstallationActionType.allCases {
            let c = instList.filter { $0.actionType == action }.count
            statsRows.append([XLSXExporter.Cell("Tác vụ: \(action.rawValue)"), XLSXExporter.Cell(String(c))])
        }
        for svc in BoxServiceType.allCases {
            let c = instList.filter { $0.service == svc }.count
            statsRows.append([XLSXExporter.Cell("Dịch vụ: \(svc.rawValue)"), XLSXExporter.Cell(String(c))])
        }

        let statsSheet = XLSXExporter.SheetSpec(
            name: "ThongKe",
            headers: ["Chỉ tiêu thống kê", "Số lượng / Giá trị"],
            rows: statsRows,
            columnWidths: [34, 22]
        )

        return XLSXExporter.buildMultiSheetWorkbook(sheets: [
            buildADBSheet(range: range, customStart: customStart, customEnd: customEnd),
            buildInstallSheet(range: range, customStart: customStart, customEnd: customEnd),
            buildHistorySheet(range: range, customStart: customStart, customEnd: customEnd),
            statsSheet
        ])
    }

    private static func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    private func persistBoxesToDefaults() {
        if let data = try? JSONEncoder().encode(boxes) {
            UserDefaults.standard.set(data, forKey: boxesKey)
        }
    }

    private func persistMacrosToDefaults() {
        if let data = try? JSONEncoder().encode(macros) {
            UserDefaults.standard.set(data, forKey: macrosKey)
        }
    }

    private func persistInstallationsToDefaults() {
        if let data = try? JSONEncoder().encode(installations) {
            UserDefaults.standard.set(data, forKey: installationsKey)
        }
    }

    private func persistHistoryToDefaults() {
        if let data = try? JSONEncoder().encode(installationHistory) {
            UserDefaults.standard.set(data, forKey: installationHistoryKey)
        }
    }

    private func persistLocalMirror() {
        guard let url = localMirrorURL else { return }
        let payload = BoxBackupPayload(boxes: boxes, macros: macros, installations: installations, installationHistory: installationHistory)
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func persistBoxes() {
        persistBoxesToDefaults()
        persistLocalMirror()
    }

    private func persistMacros() {
        persistMacrosToDefaults()
        persistLocalMirror()
    }

    private func persistInstallations() {
        persistInstallationsToDefaults()
        persistLocalMirror()
    }
}
