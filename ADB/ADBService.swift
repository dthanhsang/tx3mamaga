import Foundation
import Combine
import Security

struct BoxHealthInfo {
    var model: String = "—"
    var androidVersion: String = "—"
    var cpuTemp: String = "—"
    var ramSummary: String = "—"
    var storageSummary: String = "—"
    var uptime: String = "—"
    var checkedAt: Date = .now
}

struct LauncherOption: Identifiable, Equatable {
    var id: String { component }
    let component: String
    let packageName: String
}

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
    private var client: DirectADBClient?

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

    private func makeClient(host: String, port: UInt16, timeout: TimeInterval = 45) async throws -> DirectADBClient {
        let keyPair = try keyStore.loadOrCreate()
        let direct = DirectADBClient(
            host: host,
            port: port,
            privateKey: keyPair.privateKey,
            publicKey: keyPair.publicKey
        )
        try await direct.connect(timeout: timeout)
        return direct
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

        if let current = connectedBox, current.address == targetAddress, let client, client.isConnected {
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
            let direct = try await makeClient(host: cleanHost, port: box.port, timeout: 45)
            client = direct
            connectedBox = box
            statusText = "Đã kết nối · \(box.nickname)"
            let msg = "connected to \(targetAddress)"
            liveBoxOutput = "C:\\> adb connect \(targetAddress)\n\(msg)"
            log(.output, msg)
            return true
        } catch {
            client = nil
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
        if let client {
            client.close()
            if !silent {
                log(.command, "adb disconnect", command: "adb disconnect")
                let msg = prevAddress.map { "disconnected \($0)" } ?? "disconnected everything"
                log(.output, msg)
                liveBoxOutput = "C:\\> adb disconnect\n\(msg)"
            }
        }
        client = nil
        connectedBox = nil
        if !silent {
            statusText = "Chưa kết nối"
        }
    }

    /// Phím tắt Tắt tiếng YouTube đọc (bỏ qua B1 nếu đã kết nối, chạy nguyên 1 dòng lệnh giống hệt Windows CMD)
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

    @Published private(set) var isBatchRunning = false
    @Published private(set) var batchProgressText = ""
    @Published private(set) var healthInfo: BoxHealthInfo?
    @Published private(set) var isCheckingHealth = false
    @Published private(set) var isInstallingAPK = false
    @Published private(set) var apkProgressText = ""
    @Published private(set) var installedApps: [String] = []
    @Published private(set) var systemApps: [String] = []
    @Published private(set) var isLoadingApps = false
    @Published private(set) var launcherOptions: [LauncherOption] = []
    @Published private(set) var currentLauncher: String = ""
    @Published private(set) var isLoadingLaunchers = false
    @Published private(set) var isSyncingTime = false

    static let defaultLauncherPackages = [
        "com.android.launcher",
        "com.oranth.tvlauncher",
        "com.oranth.launcher"
    ]

    /// Cố gắng lấy địa chỉ MAC mặc định (ưu tiên eth0 -> ro.boot.mac -> wlan0 -> ip link)
    func fetchMACAddress() async -> String? {
        guard let box = connectedBox else { return nil }
        let probe = "echo ETH=$(cat /sys/class/net/eth0/address 2>/dev/null); echo BOOT=$(getprop ro.boot.mac 2>/dev/null); echo WLAN=$(cat /sys/class/net/wlan0/address 2>/dev/null); echo IPLINK=$(ip link show eth0 2>/dev/null; ip link show wlan0 2>/dev/null)"
        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 10)
                client = fresh
                activeClient = fresh
            }
            let output = try await activeClient.executeShell(probe, timeout: 8)
            if let mac = Self.extractBestMAC(from: output) {
                log(.info, "MAC của \(box.host): \(mac)")
                return mac
            }
            return nil
        } catch {
            return nil
        }
    }

    func sendKeyEvent(_ code: Int, label: String) async {
        guard connectedBox != nil else { return }
        log(.command, "adb shell input keyevent \(code)", command: "adb shell input keyevent \(code)")
        do {
            if let activeClient = client, activeClient.isConnected {
                _ = try await activeClient.executeShell("input keyevent \(code)", timeout: 5)
            } else if let box = connectedBox {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 8)
                client = fresh
                _ = try await fresh.executeShell("input keyevent \(code)", timeout: 5)
            }
            log(.output, "Đã gửi phím: \(label) (keyevent \(code))")
        } catch {
            log(.error, "Lỗi gửi phím \(label): \(error.localizedDescription)")
        }
    }

    // MARK: - Công cụ kỹ thuật: Sức khoẻ Box, Cài APK, Quản lý App

    func fetchHealthReport() async -> BoxHealthInfo? {
        guard let box = connectedBox else { return nil }
        isCheckingHealth = true
        defer { isCheckingHealth = false }

        let probe = """
        echo MODEL=$(getprop ro.product.model 2>/dev/null);
        echo AND=$(getprop ro.build.version.release 2>/dev/null);
        echo TEMP=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo "");
        echo MEM=$(grep -E "MemTotal|MemAvailable|MemFree" /proc/meminfo 2>/dev/null | tr '\\n' ';');
        echo DISK=$(df -h /data 2>/dev/null | tail -n 1);
        echo UP=$(uptime 2>/dev/null | sed 's/.*up //; s/,.*//')
        """
        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 10)
                client = fresh
                activeClient = fresh
            }
            let out = try await activeClient.executeShell(probe.replacingOccurrences(of: "\n", with: " "), timeout: 10)
            var info = BoxHealthInfo()
            for line in out.components(separatedBy: .newlines) {
                let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.hasPrefix("MODEL=") {
                    let v = String(t.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                    if !v.isEmpty { info.model = v }
                } else if t.hasPrefix("AND=") {
                    let v = String(t.dropFirst(4)).trimmingCharacters(in: .whitespaces)
                    if !v.isEmpty { info.androidVersion = "Android \(v)" }
                } else if t.hasPrefix("TEMP=") {
                    let raw = String(t.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    if let num = Double(raw), num > 0 {
                        let celsius = num > 1000 ? num / 1000.0 : num
                        info.cpuTemp = String(format: "%.1f °C", celsius)
                    }
                } else if t.hasPrefix("MEM=") {
                    let memRaw = String(t.dropFirst(4))
                    var totalKB = 0.0
                    var availKB = 0.0
                    for part in memRaw.split(separator: ";") {
                        let digits = part.filter { $0.isNumber }
                        if part.contains("MemTotal"), let v = Double(digits) { totalKB = v }
                        if part.contains("MemAvailable"), let v = Double(digits) { availKB = v }
                        if availKB == 0, part.contains("MemFree"), let v = Double(digits) { availKB = v }
                    }
                    if totalKB > 0 {
                        let totalMB = Int(totalKB / 1024)
                        let freeMB = Int(availKB / 1024)
                        let usedMB = max(0, totalMB - freeMB)
                        info.ramSummary = "\(usedMB)/\(totalMB) MB (trống \(freeMB) MB)"
                    }
                } else if t.hasPrefix("DISK=") {
                    let cols = String(t.dropFirst(5)).split(whereSeparator: { $0.isWhitespace }).map(String.init)
                    if cols.count >= 4 {
                        info.storageSummary = "Trống \(cols[3]) / \(cols[1])"
                    }
                } else if t.hasPrefix("UP=") {
                    let v = String(t.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    if !v.isEmpty { info.uptime = v }
                }
            }
            healthInfo = info
            log(.info, "Đã kiểm tra sức khoẻ Box: \(info.model) · \(info.androidVersion) · \(info.cpuTemp)")
            return info
        } catch {
            log(.error, "Lỗi kiểm tra sức khoẻ Box: \(error.localizedDescription)")
            return nil
        }
    }

    func installAPK(data: Data, fileName: String) async -> (Bool, String) {
        guard let box = connectedBox else {
            return (false, "Hãy kết nối ADB trước khi cài APK.")
        }
        isInstallingAPK = true
        apkProgressText = "Đang đẩy \(fileName) (\(data.count / 1024) KB)…"
        defer {
            isInstallingAPK = false
            apkProgressText = ""
        }

        let remotePath = "/data/local/tmp/adbbox_install.apk"
        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 15)
                client = fresh
                activeClient = fresh
            }
            log(.info, "Đẩy APK lên Box: \(fileName) (\(data.count / 1024) KB)")
            try await activeClient.pushFile(data: data, remotePath: remotePath)
            apkProgressText = "Đang cài đặt trên Box…"
            log(.command, "adb shell pm install -r -d \(remotePath)", command: "pm install -r -d \(remotePath)")
            let out = try await activeClient.executeShell("pm install -r -d \(remotePath)", timeout: 90)
            _ = try? await activeClient.executeShell("rm -f \(remotePath)", timeout: 5)
            let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
            let ok = trimmed.localizedCaseInsensitiveContains("Success")
            if ok {
                log(.output, "Cài APK thành công: \(fileName)")
                return (true, "Đã cài đặt thành công \(fileName)!")
            } else {
                log(.error, "Cài APK thất bại: \(trimmed)")
                return (false, trimmed.isEmpty ? "Cài đặt thất bại." : trimmed)
            }
        } catch {
            log(.error, "Lỗi cài APK: \(error.localizedDescription)")
            return (false, error.localizedDescription)
        }
    }

    @discardableResult
    func fetchInstalledApps() async -> (Bool, String) {
        guard let box = connectedBox else {
            return (false, "Hãy kết nối ADB trước khi tải danh sách ứng dụng.")
        }
        isLoadingApps = true
        defer { isLoadingApps = false }

        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 10)
                client = fresh
                activeClient = fresh
            }
            let userOut = try await activeClient.executeShell("pm list packages -3", timeout: 12)
            let sysOut = try await activeClient.executeShell("pm list packages -s", timeout: 15)

            func parsePackages(_ raw: String) -> [String] {
                raw.components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { $0.hasPrefix("package:") }
                    .map { String($0.dropFirst(8)).trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .sorted()
            }

            let userList = parsePackages(userOut)
            let sysList = parsePackages(sysOut)
            installedApps = userList
            systemApps = sysList
            let msg = "Đã tải \(userList.count) ứng dụng cài đặt & \(sysList.count) ứng dụng hệ thống."
            log(.info, msg)
            return (true, msg)
        } catch {
            let msg = "Lỗi tải danh sách ứng dụng: \(error.localizedDescription)"
            log(.error, msg)
            return (false, msg)
        }
    }

    func openApp(_ pkg: String) async -> (Bool, String) {
        guard let res = await runRawShell("monkey -p \(pkg) -c android.intent.category.LAUNCHER 1", recordHistory: false) else {
            return (false, "Không thể mở \(pkg). Hãy kiểm tra kết nối ADB.")
        }
        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.localizedCaseInsensitiveContains("No activities found") || out.localizedCaseInsensitiveContains("Error") {
            return (false, "Không tìm thấy màn hình khởi chạy cho \(pkg).")
        }
        return (res.succeeded, res.succeeded ? "Đã gửi lệnh mở ứng dụng \(pkg)." : (out.isEmpty ? "Mở ứng dụng thất bại." : out))
    }

    func forceStopApp(_ pkg: String) async -> (Bool, String) {
        guard let res = await runRawShell("am force-stop \(pkg)", recordHistory: false) else {
            return (false, "Không thể ép dừng \(pkg). Hãy kiểm tra kết nối ADB.")
        }
        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return (res.succeeded, res.succeeded ? "Đã ép dừng ứng dụng \(pkg)." : (out.isEmpty ? "Ép dừng thất bại." : out))
    }

    func clearAppData(_ pkg: String) async -> (Bool, String) {
        guard let res = await runRawShell("pm clear \(pkg)", recordHistory: false) else {
            return (false, "Không thể xoá dữ liệu \(pkg). Hãy kiểm tra kết nối ADB.")
        }
        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let ok = res.succeeded && out.localizedCaseInsensitiveContains("Success")
        if ok {
            return (true, "Đã xoá toàn bộ dữ liệu của \(pkg).")
        }
        return (false, out.isEmpty ? "Xoá dữ liệu \(pkg) thất bại." : "Xoá dữ liệu \(pkg) thất bại: \(out)")
    }

    func uninstallApp(_ pkg: String) async -> (Bool, String) {
        guard let res = await runRawShell("pm uninstall \(pkg)", recordHistory: false) else {
            return (false, "Không thể gỡ \(pkg). Hãy kiểm tra kết nối ADB.")
        }
        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let ok = res.succeeded && out.localizedCaseInsensitiveContains("Success")
        if ok {
            installedApps.removeAll { $0 == pkg }
            systemApps.removeAll { $0 == pkg }
            return (true, "Đã gỡ cài đặt ứng dụng \(pkg).")
        }
        return (false, out.isEmpty ? "Gỡ \(pkg) thất bại." : "Gỡ \(pkg) thất bại: \(out)")
    }

    func syncTimeFromDevice() async -> (Bool, String) {
        guard let box = connectedBox else {
            return (false, "Hãy kết nối ADB trước khi đồng bộ thời gian.")
        }
        isSyncingTime = true
        defer { isSyncingTime = false }

        let now = Date()
        let tzId = TimeZone.current.identifier
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone.current
        fmt.dateFormat = "MMddHHmmyyyy.ss"
        let androidDate = fmt.string(from: now)

        let displayFmt = DateFormatter()
        displayFmt.dateFormat = "HH:mm:ss dd/MM/yyyy"
        let displayTime = displayFmt.string(from: now)

        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 10)
                client = fresh
                activeClient = fresh
            }
            let cmd = "settings put global auto_time 0; settings put global auto_time_zone 0; setprop persist.sys.timezone \(tzId); date \(androidDate) 2>/dev/null || date -s \"\(displayTime)\" 2>/dev/null; am broadcast -a android.intent.action.TIME_SET 2>/dev/null || true; date"
            log(.command, "Đồng bộ giờ: \(displayTime) (\(tzId))", command: cmd)
            let out = try await activeClient.executeShell(cmd, timeout: 12)
            let lastLine = out.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .last(where: { !$0.isEmpty }) ?? displayTime
            let msg = "Đã đồng bộ múi giờ \(tzId) và thời gian.\nGiờ trên Box: \(lastLine)"
            log(.output, msg)
            return (true, msg)
        } catch {
            let msg = "Đồng bộ thời gian thất bại: \(error.localizedDescription)"
            log(.error, msg)
            return (false, msg)
        }
    }

    func installMultipleAPKs(items: [(name: String, data: Data)]) async -> (okCount: Int, failCount: Int, summary: String) {
        guard !items.isEmpty else {
            return (0, 0, "Chưa chọn file APK nào.")
        }
        guard let box = connectedBox else {
            return (0, items.count, "Hãy kết nối ADB trước khi cài APK.")
        }
        isInstallingAPK = true
        defer {
            isInstallingAPK = false
            apkProgressText = ""
        }

        var okCount = 0
        var failCount = 0
        var lines: [String] = []

        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 15)
                client = fresh
                activeClient = fresh
            }

            for (idx, item) in items.enumerated() {
                let remotePath = "/data/local/tmp/adbbox_install_\(idx).apk"
                apkProgressText = "Đang đẩy (\(idx + 1)/\(items.count)): \(item.name)…"
                log(.info, "Đẩy APK (\(idx + 1)/\(items.count)): \(item.name) (\(item.data.count / 1024) KB)")
                do {
                    try await activeClient.pushFile(data: item.data, remotePath: remotePath)
                    apkProgressText = "Đang cài (\(idx + 1)/\(items.count)): \(item.name)…"
                    let out = try await activeClient.executeShell("pm install -r -d \(remotePath)", timeout: 90)
                    _ = try? await activeClient.executeShell("rm -f \(remotePath)", timeout: 5)
                    let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.localizedCaseInsensitiveContains("Success") {
                        okCount += 1
                        lines.append("✓ \(item.name)")
                        log(.output, "Cài APK thành công: \(item.name)")
                    } else {
                        failCount += 1
                        lines.append("✗ \(item.name): \(trimmed.isEmpty ? "Thất bại" : trimmed)")
                        log(.error, "Cài APK thất bại (\(item.name)): \(trimmed)")
                    }
                } catch {
                    failCount += 1
                    lines.append("✗ \(item.name): \(error.localizedDescription)")
                    log(.error, "Lỗi cài APK (\(item.name)): \(error.localizedDescription)")
                }
            }
        } catch {
            return (0, items.count, "Không kết nối được Box: \(error.localizedDescription)")
        }

        let header = "Thành công \(okCount)/\(items.count) APK" + (failCount > 0 ? " (thất bại \(failCount))" : "")
        let summary = ([header] + lines).joined(separator: "\n")
        return (okCount, failCount, summary)
    }

    @discardableResult
    func fetchLaunchers() async -> (Bool, String) {
        guard let box = connectedBox else {
            return (false, "Hãy kết nối ADB trước khi quét Launcher.")
        }
        isLoadingLaunchers = true
        defer { isLoadingLaunchers = false }

        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 10)
                client = fresh
                activeClient = fresh
            }

            let curOut = (try? await activeClient.executeShell("cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME", timeout: 8)) ?? ""
            let curComp = curOut.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .last(where: { $0.contains("/") && !$0.contains(" ") }) ?? ""
            currentLauncher = curComp

            var rawList = (try? await activeClient.executeShell("pm query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME", timeout: 12)) ?? ""
            if !rawList.contains("/") {
                rawList = (try? await activeClient.executeShell("cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME", timeout: 12)) ?? ""
            }

            var seen = Set<String>()
            var options: [LauncherOption] = []
            for line in rawList.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard trimmed.contains("/"), !trimmed.contains(" "), !trimmed.hasPrefix("priority="), !trimmed.hasPrefix("name=") else { continue }
                let pkg = String(trimmed.split(separator: "/").first ?? "")
                guard !pkg.isEmpty, !seen.contains(trimmed) else { continue }
                seen.insert(trimmed)
                options.append(LauncherOption(component: trimmed, packageName: pkg))
            }

            // Bổ sung gợi ý các launcher phổ biến nếu chưa nằm trong danh sách
            let fallbackHints = ["com.stv.hotel/.MainActivity"]
            for hint in fallbackHints where !seen.contains(hint) {
                let pkg = String(hint.split(separator: "/").first ?? "")
                let check = (try? await activeClient.executeShell("pm path \(pkg)", timeout: 5)) ?? ""
                if check.contains("package:") {
                    seen.insert(hint)
                    options.append(LauncherOption(component: hint, packageName: pkg))
                }
            }

            options.sort { $0.component < $1.component }
            launcherOptions = options
            let msg = "Tìm thấy \(options.count) ứng dụng có Launcher."
            log(.info, msg)
            return (true, msg)
        } catch {
            let msg = "Lỗi quét Launcher: \(error.localizedDescription)"
            log(.error, msg)
            return (false, msg)
        }
    }

    func setDefaultLauncher(component: String, disableDefaults: Bool) async -> (Bool, String) {
        guard let box = connectedBox else {
            return (false, "Hãy kết nối ADB trước khi đổi Launcher.")
        }
        let targetPkg = String(component.split(separator: "/").first ?? "")
        var commands: [String] = []
        if disableDefaults {
            for pkg in Self.defaultLauncherPackages where pkg != targetPkg {
                commands.append("pm disable-user --user 0 \(pkg)")
            }
        }
        commands.append("cmd package set-home-activity \(component)")

        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 10)
                client = fresh
                activeClient = fresh
            }

            var reportLines: [String] = []
            var setHomeOK = false
            for cmd in commands {
                log(.command, "adb shell \(cmd)", command: cmd)
                let out = (try? await activeClient.executeShell(cmd, timeout: 10)) ?? ""
                let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
                if cmd.hasPrefix("cmd package set-home-activity") {
                    let failed = trimmed.localizedCaseInsensitiveContains("error") || trimmed.localizedCaseInsensitiveContains("exception") || trimmed.localizedCaseInsensitiveContains("unknown")
                    setHomeOK = !failed
                    reportLines.append("\(setHomeOK ? "✓" : "✗") \(cmd)" + (trimmed.isEmpty ? "" : " → \(trimmed)"))
                } else {
                    reportLines.append("• \(cmd)" + (trimmed.isEmpty ? "" : " → \(trimmed)"))
                }
            }
            if setHomeOK {
                currentLauncher = component
                log(.output, "Đã đặt Launcher mặc định: \(component)")
                return (true, "Đã đặt Launcher mặc định: \(component)\n\n" + reportLines.joined(separator: "\n"))
            }
            log(.error, "Đặt Launcher thất bại: \(component)")
            return (false, "Không đặt được Launcher \(component)\n\n" + reportLines.joined(separator: "\n"))
        } catch {
            let msg = "Lỗi đổi Launcher: \(error.localizedDescription)"
            log(.error, msg)
            return (false, msg)
        }
    }

    func enableDefaultLaunchers() async -> (Bool, String) {
        guard let box = connectedBox else {
            return (false, "Hãy kết nối ADB trước.")
        }
        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 10)
                client = fresh
                activeClient = fresh
            }
            var lines: [String] = []
            for pkg in Self.defaultLauncherPackages {
                let cmd = "pm enable \(pkg)"
                let out = (try? await activeClient.executeShell(cmd, timeout: 8)) ?? ""
                let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
                lines.append("• \(cmd)" + (trimmed.isEmpty ? "" : " → \(trimmed)"))
            }
            log(.info, "Đã gửi lệnh bật lại các Launcher gốc.")
            return (true, lines.joined(separator: "\n"))
        } catch {
            return (false, error.localizedDescription)
        }
    }

    /// Chạy hàng loạt phím tắt Tắt YT đọc trên nhiều Box
    func runBatchMuteYouTube(
        boxes: [AndroidBox],
        onResult: @escaping (AndroidBox, Bool, String?) -> Void
    ) async {
        guard !isBatchRunning, !boxes.isEmpty else { return }
        isBatchRunning = true
        defer {
            isBatchRunning = false
            batchProgressText = ""
        }

        var okCount = 0
        for (idx, box) in boxes.enumerated() {
            batchProgressText = "Đang chạy \(idx + 1)/\(boxes.count): \(box.host)"
            log(.info, "Hàng loạt [\(idx + 1)/\(boxes.count)]: \(box.address)")
            let connected = await connect(to: box)
            guard connected else {
                onResult(box, false, nil)
                continue
            }
            let mac = await fetchMACAddress()
            let ok = (await runRawShell(Self.muteYouTubeCommand, recordHistory: true))?.succeeded ?? false
            if ok { okCount += 1 }
            onResult(box, ok, mac)
        }
        log(.info, "Hoàn tất chạy hàng loạt: \(okCount)/\(boxes.count) Box OK.")
    }

    private static func extractBestMAC(from raw: String) -> String? {
        let pattern = "([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }

        func findValid(in text: String, allowPlaceholder: Bool) -> String? {
            let range = NSRange(text.startIndex..., in: text)
            for match in regex.matches(in: text, range: range) {
                guard let r = Range(match.range, in: text) else { continue }
                let mac = String(text[r]).uppercased()
                if mac == "00:00:00:00:00:00" || mac == "FF:FF:FF:FF:FF:FF" { continue }
                if !allowPlaceholder && mac == "02:00:00:00:00:00" { continue }
                return mac
            }
            return nil
        }

        let lines = raw.components(separatedBy: .newlines)
        let ethLine = lines.first(where: { $0.hasPrefix("ETH=") }) ?? ""
        let bootLine = lines.first(where: { $0.hasPrefix("BOOT=") }) ?? ""
        let wlanLine = lines.first(where: { $0.hasPrefix("WLAN=") }) ?? ""

        return findValid(in: ethLine, allowPlaceholder: false)
            ?? findValid(in: bootLine, allowPlaceholder: false)
            ?? findValid(in: wlanLine, allowPlaceholder: false)
            ?? findValid(in: raw, allowPlaceholder: false)
            ?? findValid(in: raw, allowPlaceholder: true)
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

        do {
            let activeClient: DirectADBClient
            if let existing = client, existing.isConnected {
                activeClient = existing
            } else {
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 15)
                client = fresh
                activeClient = fresh
            }
            let outputText = try await activeClient.executeShell(command, timeout: 20)
            return finishSuccess(command: command, cmdDisplay: cmdDisplay, outputText: outputText, start: start, recordHistory: recordHistory)
        } catch {
            // Tự kết nối lại 1 lần nếu Box đóng socket TCP cũ
            do {
                client?.close()
                client = nil
                let fresh = try await makeClient(host: box.host, port: box.port, timeout: 15)
                client = fresh
                let outputText = try await fresh.executeShell(command, timeout: 20)
                return finishSuccess(command: command, cmdDisplay: cmdDisplay, outputText: outputText, start: start, recordHistory: recordHistory)
            } catch let retryError {
                let elapsedMs = Int(Date().timeIntervalSince(start) * 1000)
                let message = Self.friendlyMessage(retryError, address: box.address)
                lastError = message
                liveBoxOutput = "C:\\> \(cmdDisplay)\n\(message)"
                if recordHistory {
                    commandHistory.insert(
                        CommandEntry(command: command, output: message, succeeded: false, exitCode: nil, durationMs: elapsedMs),
                        at: 0
                    )
                }
                log(.error, "\(message) (\(elapsedMs) ms)")
                return nil
            }
        }
    }

    private func finishSuccess(
        command: String,
        cmdDisplay: String,
        outputText: String,
        start: Date,
        recordHistory: Bool
    ) -> RawShellResult {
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
                CommandEntry(command: command, output: displayOutput, succeeded: succeeded, exitCode: nil, durationMs: elapsedMs),
                at: 0
            )
            if commandHistory.count > 60 { commandHistory.removeSubrange(60...) }
        }

        log(succeeded ? .output : .error, "\(displayOutput)\n[\(elapsedMs) ms]")
        return RawShellResult(output: cleaned, succeeded: succeeded)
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

    private static func normalizedShellCommand(_ value: String) -> String {
        var command = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if command.hasPrefix("adb shell ") {
            command = String(command.dropFirst("adb shell ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if command == "adb shell" {
            return ""
        } else if command.hasPrefix("adb ") {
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
        return command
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
