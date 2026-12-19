import Foundation
import Combine
import Network

struct TeamMember: Identifiable, Codable, Hashable {
    var id: String { uid }
    let uid: String
    let displayName: String
    let isOwner: Bool
    let joinedAt: Date
    var lastActiveAt: Date?
}

struct OwnedTeamInfo: Identifiable, Codable, Hashable {
    var id: String { code }
    let code: String
    let name: String
    let adminPin: String
    let createdAt: Date
}

/// Đồng bộ dữ liệu nhóm (CHỈ riêng phần Lắp đặt & Nhật ký thay đổi) lên Firebase Cloud Firestore
/// thuần Swift REST API (`URLSession`) + Anonymous Auth ẩn danh ngầm — không cần Firebase SDK hay form login.
/// Ghi song song snapshot nhanh + subcollection `boxes` và `history` dễ đọc trực tiếp trên Firebase Console.
@MainActor
final class FirebaseTeamSync: ObservableObject {
    @Published var projectId: String {
        didSet { UserDefaults.standard.set(projectId.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.projectIdKey) }
    }
    @Published var webAPIKey: String {
        didSet { UserDefaults.standard.set(webAPIKey.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.apiKeyKey) }
    }
    @Published var displayName: String {
        didSet {
            let clean = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(clean, forKey: Self.displayNameKey)
        }
    }
    @Published private(set) var teamCode: String
    @Published private(set) var teamName: String
    @Published private(set) var isOwner: Bool
    @Published private(set) var adminPin: String
    @Published private(set) var ownedTeams: [OwnedTeamInfo] = []
    @Published private(set) var members: [TeamMember] = []
    private var kickedUids: [String] = []
    @Published private(set) var uid: String
    @Published private(set) var isOnline = false
    @Published private(set) var isSyncing = false
    @Published private(set) var hasPendingSync: Bool
    @Published private(set) var lastSyncText = "Chưa đồng bộ Cloud"
    @Published private(set) var lastError: String?

    private var idToken: String
    private let pathMonitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "dts.adb.firebase.netmon")
    private var autoFlushHandler: (() async -> Void)?
    private var pollTask: Task<Void, Never>?
    private var lastRemoteUpdatedAt = ""

    private static let projectIdKey = "dts.fb.projectId.v1"
    private static let apiKeyKey = "dts.fb.apiKey.v1"
    private static let displayNameKey = "dts.fb.displayName.v1"
    private static let teamCodeKey = "dts.fb.teamCode.v1"
    private static let teamNameKey = "dts.fb.teamName.v1"
    private static let isOwnerKey = "dts.fb.isOwner.v1"
    private static let adminPinKey = "dts.fb.adminPin.v1"
    private static let ownedTeamsKey = "dts.fb.ownedTeams.v1"
    private static let uidKey = "dts.fb.uid.v1"
    private static let idTokenKey = "dts.fb.idToken.v1"
    private static let pendingSyncKey = "dts.fb.pendingSync.v1"

    init() {
        let d = UserDefaults.standard
        let defaultProjectId = "dts-1f1a8"
        let defaultWebAPIKey = "AIzaSyA6HAx3mMKxITcGDHeUo7eBj_IbukeE2gs"
        let savedProj = d.string(forKey: Self.projectIdKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let savedKey = d.string(forKey: Self.apiKeyKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.projectId = savedProj.isEmpty ? defaultProjectId : savedProj
        self.webAPIKey = savedKey.isEmpty ? defaultWebAPIKey : savedKey
        self.displayName = d.string(forKey: Self.displayNameKey) ?? "Kỹ thuật viên"
        self.teamCode = d.string(forKey: Self.teamCodeKey) ?? ""
        self.teamName = d.string(forKey: Self.teamNameKey) ?? ""
        self.isOwner = d.bool(forKey: Self.isOwnerKey)
        self.adminPin = d.string(forKey: Self.adminPinKey) ?? ""
        self.uid = d.string(forKey: Self.uidKey) ?? ""
        self.idToken = d.string(forKey: Self.idTokenKey) ?? ""
        self.hasPendingSync = d.bool(forKey: Self.pendingSyncKey)

        if let raw = d.data(forKey: Self.ownedTeamsKey),
           let decoded = try? JSONDecoder().decode([OwnedTeamInfo].self, from: raw) {
            self.ownedTeams = decoded
        }

        startNetworkMonitor()
    }

    var isConfigured: Bool {
        !projectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !webAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isInTeam: Bool {
        !teamCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var effectiveActorName: String {
        let clean = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "Kỹ thuật viên" : clean
    }

    func setAutoFlushHandler(_ handler: @escaping () async -> Void) {
        autoFlushHandler = handler
    }

    func startAutoPolling(store: BoxStore) {
        pollTask?.cancel()
        pollTask = Task { [weak self, weak store] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard !Task.isCancelled, let self, let store else { break }
                if self.isConfigured && self.isInTeam && self.isOnline && !self.isSyncing {
                    await self.pullAndMergeSilent(store: store)
                }
            }
        }
    }

    func markPendingSync() {
        guard isInTeam else { return }
        hasPendingSync = true
        UserDefaults.standard.set(true, forKey: Self.pendingSyncKey)
    }

    private func clearPendingSync() {
        hasPendingSync = false
        UserDefaults.standard.set(false, forKey: Self.pendingSyncKey)
    }

    private func startNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let online = (path.status == .satisfied)
            Task { @MainActor in
                guard let self else { return }
                let becameOnline = online && !self.isOnline
                self.isOnline = online
                if becameOnline && self.isConfigured && self.isInTeam && self.hasPendingSync {
                    await self.autoFlushHandler?()
                }
            }
        }
        pathMonitor.start(queue: monitorQueue)
    }

    deinit {
        pollTask?.cancel()
        pathMonitor.cancel()
    }

    // MARK: - Firebase Anonymous Auth (ẩn danh ngầm)

    private func ensureAnonymousAuth() async throws -> String {
        guard isConfigured else { throw SyncError.missingConfig }
        if !uid.isEmpty && !idToken.isEmpty { return idToken }

        let key = webAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=\(key)") else {
            throw SyncError.invalidURL
        }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data("{\"returnSecureToken\":true}".utf8)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let localId = json["localId"] as? String,
              let token = json["idToken"] as? String else {
            let errText = Self.extractAPIError(data) ?? "Không xác thực ẩn danh được trên Firebase."
            throw SyncError.server(errText)
        }
        self.uid = localId
        self.idToken = token
        UserDefaults.standard.set(localId, forKey: Self.uidKey)
        UserDefaults.standard.set(token, forKey: Self.idTokenKey)
        return token
    }

    private func firestoreBaseURL(code: String) -> String {
        let proj = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        return "https://firestore.googleapis.com/v1/projects/\(proj)/databases/(default)/documents/teams/\(cleanCode)"
    }

    private func firestoreDocURL(code: String) -> URL? {
        URL(string: firestoreBaseURL(code: code))
    }

    // MARK: - Tạo nhiều nhóm (mã ngẫu nhiên 6 chữ số) / Tham gia nhóm (khóa khi đã vào 1 nhóm)

    func createTeam(name: String, store: BoxStore) async -> (Bool, String) {
        guard isConfigured else {
            let msg = "Chưa cấu hình Project ID / Web API Key Firebase."
            lastError = msg
            return (false, msg)
        }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        do {
            _ = try await ensureAnonymousAuth()
            let code = Self.generate6DigitCode()
            let pin = Self.generate6DigitCode()
            let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Nhóm \(code)"
                : name.trimmingCharacters(in: .whitespacesAndNewlines)

            let info = OwnedTeamInfo(code: code, name: cleanName, adminPin: pin, createdAt: .now)
            ownedTeams.removeAll { $0.code == code }
            ownedTeams.insert(info, at: 0)
            persistOwnedTeams()

            teamCode = code
            teamName = cleanName
            isOwner = true
            adminPin = pin
            members = [TeamMember(uid: uid, displayName: effectiveActorName, isOwner: true, joinedAt: .now)]
            kickedUids = []
            saveTeamMeta()

            let (ok, msg) = await pushSnapshotInternal(store: store, createNew: true)
            if ok {
                return (true, "Đã tạo nhóm \"\(cleanName)\"!\n• Mã nhóm (6 chữ số): \(code)\n• Mã quản trị Trưởng nhóm: \(pin)")
            }
            return (false, msg)
        } catch {
            let msg = error.localizedDescription
            lastError = msg
            return (false, msg)
        }
    }

    func switchToOwnedTeam(_ info: OwnedTeamInfo, store: BoxStore) async -> (Bool, String) {
        guard isConfigured else { return (false, "Chưa cấu hình Firebase.") }
        teamCode = info.code
        teamName = info.name
        isOwner = true
        adminPin = info.adminPin
        saveTeamMeta()
        return await syncNow(store: store, silent: false)
    }

    func joinTeam(code: String, store: BoxStore) async -> (Bool, String) {
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isInTeam else {
            return (false, "Bạn đang ở nhóm \(teamCode). Đã vào 1 nhóm thì không thể vào nhóm khác — hãy rời nhóm hiện tại trước.")
        }
        guard cleanCode.count == 6, cleanCode.allSatisfy(\.isNumber) else {
            return (false, "Mã nhóm phải gồm đúng 6 chữ số.")
        }
        guard isConfigured else {
            return (false, "Chưa cấu hình Firebase.")
        }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        do {
            let token = try await ensureAnonymousAuth()
            guard let url = firestoreDocURL(code: cleanCode) else { throw SyncError.invalidURL }
            var req = URLRequest(url: url, timeoutInterval: 15)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw SyncError.server("Không nhận được phản hồi từ Firestore.")
            }
            if http.statusCode == 404 {
                return (false, "Không tìm thấy nhóm có mã \(cleanCode). Hãy kiểm tra lại 6 chữ số.")
            }
            if http.statusCode == 401 {
                idToken = ""
                let freshToken = try await ensureAnonymousAuth()
                return await joinTeamRetryWithToken(code: cleanCode, token: freshToken, store: store)
            }
            guard (200...299).contains(http.statusCode) else {
                throw SyncError.server(Self.extractAPIError(data) ?? "Lỗi Firestore HTTP \(http.statusCode)")
            }

            let parsed = try Self.parseTeamDocument(data)
            if parsed.kickedUids.contains(uid) {
                return (false, "Bạn đã bị trưởng nhóm mời ra khỏi nhóm \(cleanCode).")
            }
            teamCode = cleanCode
            teamName = parsed.teamName.isEmpty ? "Nhóm \(cleanCode)" : parsed.teamName
            isOwner = (parsed.ownerUid == uid) || ownedTeams.contains(where: { $0.code == cleanCode })
            if !isOwner { adminPin = "" }
            kickedUids = parsed.kickedUids
            var mergedMembers = parsed.members.filter { $0.uid != uid }
            mergedMembers.append(TeamMember(uid: uid, displayName: effectiveActorName, isOwner: isOwner, joinedAt: .now))
            members = mergedMembers.sorted { ($0.isOwner ? 0 : 1) < ($1.isOwner ? 0 : 1) }
            saveTeamMeta()

            store.mergeFromCloud(installations: parsed.installations, history: parsed.history)
            _ = await pushSnapshotInternal(store: store, createNew: false)
            clearPendingSync()
            updateTimestampText("Đã vào nhóm & đồng bộ lúc")
            return (true, "Đã vào nhóm \"\(teamName)\" (\(cleanCode))!\nĐã tải \(parsed.installations.count) box & \(parsed.history.count) nhật ký.")
        } catch {
            let msg = error.localizedDescription
            lastError = msg
            return (false, msg)
        }
    }

    private func joinTeamRetryWithToken(code: String, token: String, store: BoxStore) async -> (Bool, String) {
        guard let url = firestoreDocURL(code: code) else { return (false, "URL không hợp lệ.") }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let parsed = try? Self.parseTeamDocument(data) else {
            return (false, "Không tải được dữ liệu nhóm sau khi làm mới xác thực.")
        }
        teamCode = code
        teamName = parsed.teamName.isEmpty ? "Nhóm \(code)" : parsed.teamName
        isOwner = (parsed.ownerUid == uid) || ownedTeams.contains(where: { $0.code == code })
        saveTeamMeta()
        store.mergeFromCloud(installations: parsed.installations, history: parsed.history)
        clearPendingSync()
        updateTimestampText("Đã đồng bộ lúc")
        return (true, "Đã vào nhóm \"\(teamName)\" (\(code))!")
    }

    func leaveTeam() {
        teamCode = ""
        teamName = ""
        isOwner = false
        adminPin = ""
        members = []
        kickedUids = []
        lastRemoteUpdatedAt = ""
        clearPendingSync()
        lastSyncText = "Chưa tham gia nhóm"
        saveTeamMeta()
    }

    // MARK: - Đồng bộ tự động & thủ công (ghi cả bản đọc trực tiếp dễ nhìn trên Firebase Console)

    func syncNow(store: BoxStore, silent: Bool = false) async -> (Bool, String) {
        guard isInTeam else { return (false, "Chưa tham gia hoặc tạo nhóm.") }
        guard isConfigured else { return (false, "Chưa cấu hình Firebase.") }
        guard isOnline else {
            markPendingSync()
            return (false, "Đang offline — dữ liệu đã lưu trên máy và sẽ tự đẩy lên Cloud khi có mạng.")
        }
        if isSyncing { return (false, "Đang đồng bộ…") }
        isSyncing = true
        lastError = nil
        defer { isSyncing = false }

        await pullAndMergeSilent(store: store)
        let res = await pushSnapshotInternal(store: store, createNew: false)
        if !res.0 && !silent { lastError = res.1 }
        return res
    }

    func pullAndMergeSilent(store: BoxStore) async {
        guard let token = try? await ensureAnonymousAuth(),
              let url = firestoreDocURL(code: teamCode) else { return }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let parsed = try? Self.parseTeamDocument(data) else { return }
        if !uid.isEmpty && parsed.kickedUids.contains(uid) {
            leaveTeam()
            lastError = "Bạn đã bị trưởng nhóm mời ra khỏi nhóm."
            return
        }
        let remoteMarker = "\(parsed.updatedAt)|\(parsed.installations.count)|\(parsed.history.count)|\(parsed.members.count)|\(parsed.kickedUids.count)"
        guard remoteMarker != lastRemoteUpdatedAt else { return }
        lastRemoteUpdatedAt = remoteMarker
        if !parsed.teamName.isEmpty { teamName = parsed.teamName }
        isOwner = (parsed.ownerUid == uid) || isOwner
        if !parsed.members.isEmpty {
            members = parsed.members.sorted { ($0.isOwner ? 0 : 1) < ($1.isOwner ? 0 : 1) }
        }
        kickedUids = parsed.kickedUids
        store.mergeFromCloud(installations: parsed.installations, history: parsed.history)
        updateTimestampText("Tự cập nhật lúc")
        saveTeamMeta()
    }

    private func pushSnapshotInternal(store: BoxStore, createNew: Bool) async -> (Bool, String) {
        do {
            var token = try await ensureAnonymousAuth()
            guard let url = firestoreDocURL(code: teamCode) else { throw SyncError.invalidURL }

            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let instStr = String(data: try encoder.encode(store.installations), encoding: .utf8) ?? "[]"
            let histStr = String(data: try encoder.encode(store.installationHistory), encoding: .utf8) ?? "[]"

            let f = DateFormatter()
            f.dateFormat = "dd/MM/yyyy HH:mm"
            let nowReadable = f.string(from: .now)

            if !uid.isEmpty {
                let others = members.filter { $0.uid != uid }
                let existing = members.first(where: { $0.uid == uid })
                let me = TeamMember(uid: uid, displayName: effectiveActorName, isOwner: isOwner, joinedAt: existing?.joinedAt ?? .now, lastActiveAt: .now)
                members = (others + [me]).sorted { ($0.isOwner ? 0 : 1) < ($1.isOwner ? 0 : 1) }
            }
            let activeCount = store.installations.filter { $0.actionType != .retrieve }.count
            let retrievedCount = store.installations.filter { $0.actionType == .retrieve }.count

            var fields: [String: Any] = [
                "teamName": ["stringValue": teamName],
                "teamCode": ["stringValue": teamCode],
                "ownerUid": ["stringValue": isOwner ? uid : ""],
                "ownerName": ["stringValue": isOwner ? effectiveActorName : ""],
                "soBoxDangChay": ["integerValue": String(activeCount)],
                "soBoxDaThuHoi": ["integerValue": String(retrievedCount)],
                "tongNhatKy": ["integerValue": String(store.installationHistory.count)],
                "capNhatLuc": ["stringValue": nowReadable],
                "nguoiCapNhat": ["stringValue": effectiveActorName],
                "installationsJson": ["stringValue": instStr],
                "historyJson": ["stringValue": histStr],
                "membersJson": ["stringValue": String(data: (try? encoder.encode(members)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]"],
                "kickedUidsJson": ["stringValue": String(data: (try? JSONEncoder().encode(kickedUids)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]"]
            ]
            if createNew && !adminPin.isEmpty {
                fields["adminPin"] = ["stringValue": adminPin]
            }

            let body = try JSONSerialization.data(withJSONObject: ["fields": fields])
            var req = URLRequest(url: url, timeoutInterval: 20)
            req.httpMethod = "PATCH"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.httpBody = body

            var (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode == 401 {
                idToken = ""
                token = try await ensureAnonymousAuth()
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                (data, resp) = try await URLSession.shared.data(for: req)
            }
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                markPendingSync()
                let msg = Self.extractAPIError(data) ?? "Không đẩy được lên Firestore."
                return (false, msg)
            }

            // Ghi song song subcollection `boxes` và `history` dạng từng document riêng dễ nhìn trực tiếp trên Firebase Console!
            await mirrorReadableDocuments(store: store, token: token, dateFormatter: f)

            clearPendingSync()
            updateTimestampText("Đã đồng bộ Cloud lúc")
            return (true, "Đã đồng bộ \(store.installations.count) box & \(store.installationHistory.count) nhật ký lên nhóm \(teamCode).")
        } catch {
            markPendingSync()
            return (false, "Lỗi đồng bộ: \(error.localizedDescription)")
        }
    }

    private func mirrorReadableDocuments(store: BoxStore, token: String, dateFormatter: DateFormatter) async {
        let base = firestoreBaseURL(code: teamCode)
        // Mirror từng Box vào teams/{code}/boxes/{id}
        for item in store.installations.prefix(100) {
            guard let url = URL(string: "\(base)/boxes/\(item.id.uuidString)") else { continue }
            let fields: [String: Any] = [
                "mac": ["stringValue": item.macAddress],
                "macCu": ["stringValue": item.oldMacAddress ?? ""],
                "dichVu": ["stringValue": item.service.rawValue],
                "dichVuCu": ["stringValue": item.previousService?.rawValue ?? ""],
                "trangThai": ["stringValue": item.actionType == .retrieve ? "Đã thu hồi" : "Đang hoạt động"],
                "loaiTacVu": ["stringValue": item.actionType.rawValue],
                "diaChi": ["stringValue": item.address],
                "phong": ["stringValue": item.room ?? ""],
                "email": ["stringValue": item.email ?? ""],
                "ghiChu": ["stringValue": item.note ?? ""],
                "thoiGian": ["stringValue": dateFormatter.string(from: item.installedAt)]
            ]
            guard let body = try? JSONSerialization.data(withJSONObject: ["fields": fields]) else { continue }
            var req = URLRequest(url: url, timeoutInterval: 10)
            req.httpMethod = "PATCH"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.httpBody = body
            _ = try? await URLSession.shared.data(for: req)
        }

        // Mirror 40 dòng nhật ký mới nhất vào teams/{code}/history/{id}
        for h in store.installationHistory.prefix(40) {
            guard let url = URL(string: "\(base)/history/\(h.id.uuidString)") else { continue }
            let fields: [String: Any] = [
                "thoiGian": ["stringValue": dateFormatter.string(from: h.timestamp)],
                "loaiTacVu": ["stringValue": h.actionType.rawValue],
                "chiTiet": ["stringValue": h.summary],
                "mac": ["stringValue": h.macAddress],
                "macCu": ["stringValue": h.oldMacAddress ?? ""],
                "dichVu": ["stringValue": h.service.rawValue],
                "dichVuCu": ["stringValue": h.previousService?.rawValue ?? ""],
                "diaChi": ["stringValue": h.address],
                "phong": ["stringValue": h.room ?? ""],
                "ghiChu": ["stringValue": h.note ?? ""],
                "nguoiThaoTac": ["stringValue": h.updatedBy ?? effectiveActorName]
            ]
            guard let body = try? JSONSerialization.data(withJSONObject: ["fields": fields]) else { continue }
            var req = URLRequest(url: url, timeoutInterval: 10)
            req.httpMethod = "PATCH"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.httpBody = body
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    private func saveTeamMeta() {
        let d = UserDefaults.standard
        d.set(teamCode, forKey: Self.teamCodeKey)
        d.set(teamName, forKey: Self.teamNameKey)
        d.set(isOwner, forKey: Self.isOwnerKey)
        d.set(adminPin, forKey: Self.adminPinKey)
    }

    private func persistOwnedTeams() {
        if let data = try? JSONEncoder().encode(ownedTeams) {
            UserDefaults.standard.set(data, forKey: Self.ownedTeamsKey)
        }
    }

    private func updateTimestampText(_ prefix: String) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm dd/MM"
        lastSyncText = "\(prefix) \(f.string(from: .now))"
    }

    private static func generate6DigitCode() -> String {
        String(Int.random(in: 100000...999999))
    }

    private static func extractAPIError(_ data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let err = json["error"] as? [String: Any],
              let msg = err["message"] as? String else { return nil }
        return msg
    }

    private struct ParsedTeam {
        let teamName: String
        let ownerUid: String
        let updatedAt: String
        let installations: [BoxInstallation]
        let history: [InstallationHistoryEntry]
        let members: [TeamMember]
        let kickedUids: [String]
    }

    private static func parseTeamDocument(_ data: Data) throws -> ParsedTeam {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let fields = json["fields"] as? [String: Any] else {
            throw SyncError.server("Dữ liệu nhóm Firestore không hợp lệ.")
        }
        func str(_ key: String) -> String {
            (fields[key] as? [String: Any])?["stringValue"] as? String ?? ""
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let instData = Data(str("installationsJson").utf8)
        let histData = Data(str("historyJson").utf8)
        let inst = (try? decoder.decode([BoxInstallation].self, from: instData)) ?? []
        let hist = (try? decoder.decode([InstallationHistoryEntry].self, from: histData)) ?? []
        let memData = Data(str("membersJson").utf8)
        let kickData = Data(str("kickedUidsJson").utf8)
        let mems = (try? decoder.decode([TeamMember].self, from: memData)) ?? []
        let kicked = (try? JSONDecoder().decode([String].self, from: kickData)) ?? []
        return ParsedTeam(
            teamName: str("teamName"),
            ownerUid: str("ownerUid"),
            updatedAt: str("capNhatLuc"),
            installations: inst,
            history: hist,
            members: mems,
            kickedUids: kicked
        )
    }

    func kickMember(_ member: TeamMember, store: BoxStore) async -> (Bool, String) {
        guard isInTeam else { return (false, "Chưa tham gia nhóm.") }
        guard isOwner else { return (false, "Chỉ Trưởng nhóm mới có quyền kích thành viên.") }
        guard !member.isOwner && member.uid != uid else { return (false, "Không thể kích Trưởng nhóm.") }
        isSyncing = true
        defer { isSyncing = false }
        members.removeAll { $0.uid == member.uid }
        if !kickedUids.contains(member.uid) { kickedUids.append(member.uid) }
        let (ok, msg) = await pushSnapshotInternal(store: store, createNew: false)
        if ok {
            return (true, "Đã mời \(member.displayName) ra khỏi nhóm.")
        }
        return (false, msg)
    }

    func formatLastActive(_ date: Date?) -> String {
        guard let date else { return "Đã tham gia" }
        let diff = max(0, Int(Date().timeIntervalSince(date)))
        if diff < 120 { return "Online • Vừa xong" }
        if diff < 3600 { return "\(diff / 60) phút trước" }
        if diff < 86400 { return "\(diff / 3600) giờ trước" }
        return "\(diff / 86400) ngày trước"
    }

    func deleteOwnedTeam(code: String) {
        ownedTeams.removeAll { $0.code == code }
        persistOwnedTeams()
    }

    func transferOwnership(to target: TeamMember, store: BoxStore) async -> (Bool, String) {
        guard isInTeam, isOwner else { return (false, "Chỉ Trưởng nhóm mới có quyền chuyển quyền.") }
        isSyncing = true
        defer { isSyncing = false }
        members = members.map {
            TeamMember(uid: $0.uid, displayName: $0.displayName, isOwner: ($0.uid == target.uid), joinedAt: $0.joinedAt, lastActiveAt: $0.lastActiveAt)
        }.sorted { ($0.isOwner ? 0 : 1) < ($1.isOwner ? 0 : 1) }
        isOwner = false
        saveTeamMeta()
        guard let token = try? await ensureAnonymousAuth(),
              let url = firestoreDocURL(code: teamCode) else { return (false, "Lỗi xác thực Firebase.") }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let memStr = String(data: (try? enc.encode(members)) ?? Data("[]".utf8), encoding: .utf8) ?? "[]"
        let fields: [String: Any] = [
            "ownerUid": ["stringValue": target.uid],
            "membersJson": ["stringValue": memStr]
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: ["fields": fields]) else { return (false, "Lỗi dữ liệu.") }
        var patchURL = URLComponents(url: url, resolvingAgainstBaseURL: false)
        patchURL?.queryItems = [
            URLQueryItem(name: "updateMask.fieldPaths", value: "ownerUid"),
            URLQueryItem(name: "updateMask.fieldPaths", value: "membersJson")
        ]
        guard let finalURL = patchURL?.url else { return (false, "URL không hợp lệ.") }
        var req = URLRequest(url: finalURL, timeoutInterval: 15)
        req.httpMethod = "PATCH"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = body
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return (false, "Không cập nhật được quyền Trưởng nhóm.")
        }
        return (true, "Đã chuyển quyền Trưởng nhóm cho \(target.displayName).")
    }

    func rotateTeamCode(store: BoxStore) async -> (Bool, String) {
        guard isInTeam, isOwner else { return (false, "Chỉ Trưởng nhóm mới đổi được mã mời.") }
        isSyncing = true
        defer { isSyncing = false }
        let oldCode = teamCode
        let newCode = Self.generate6DigitCode()
        teamCode = newCode
        if let idx = ownedTeams.firstIndex(where: { $0.code == oldCode }) {
            let old = ownedTeams[idx]
            ownedTeams[idx] = OwnedTeamInfo(code: newCode, name: old.name, adminPin: old.adminPin, createdAt: old.createdAt)
            persistOwnedTeams()
        }
        saveTeamMeta()
        let (ok, msg) = await pushSnapshotInternal(store: store, createNew: true)
        if ok {
            return (true, "Đã đổi mã mời nhóm: \(oldCode) → \(newCode)")
        }
        return (false, msg)
    }

    private enum SyncError: LocalizedError {
        case missingConfig
        case invalidURL
        case server(String)

        var errorDescription: String? {
            switch self {
            case .missingConfig: return "Chưa cấu hình Project ID / Web API Key Firebase."
            case .invalidURL: return "URL Firebase không hợp lệ."
            case .server(let m): return m
            }
        }
    }
}
