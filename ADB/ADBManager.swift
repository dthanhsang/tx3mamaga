import Foundation
import SwiftUI
import Combine
import Network
import SwiftADB

struct StorageMetric {
    var usedMB: Double = 0
    var totalMB: Double = 0

    var progress: Double {
        guard totalMB > 0 else { return 0 }
        return min(max(usedMB / totalMB, 0), 1)
    }

    var usedText: String { formatSize(usedMB) }
    var totalText: String { formatSize(totalMB) }
    var freeText: String { formatSize(max(totalMB - usedMB, 0)) }

    private func formatSize(_ mb: Double) -> String {
        if mb >= 1024 {
            return String(format: "%.2f GB", mb / 1024.0)
        }
        return String(format: "%.0f MB", mb)
    }
}

struct ADBCommandLog: Identifiable {
    let id = UUID()
    let time: String
    let command: String
    let output: String
    let isError: Bool
}

@MainActor
final class ADBManager: ObservableObject {
    // Các thuộc tính kết nối & trạng thái gốc (giữ nguyên)
    @Published private(set) var isConnected = false
    @Published private(set) var status = "Chưa kết nối"
    @Published private(set) var deviceIP = ""
    @Published private(set) var lastError: String?

    // Thuộc tính mạng nội bộ & quét IP
    @Published private(set) var localPhoneIP = ""
    @Published private(set) var detectedSubnet = "192.168.1"
    @Published private(set) var isScanning = false
    @Published private(set) var scanProgress: Double = 0
    @Published private(set) var discoveredIPs: [String] = []
    @Published private(set) var scanMessage: String?
    @Published private(set) var recentIPs: [String] = []

    // Thuộc tính RAM, Bộ nhớ, Dọn dẹp & Terminal ADB
    @Published private(set) var deviceModel = ""
    @Published private(set) var ramInfo = StorageMetric()
    @Published private(set) var storageInfo = StorageMetric()
    @Published private(set) var isCleaning = false
    @Published private(set) var lastCleanSummary: String?
    @Published private(set) var isRunningCommand = false
    @Published private(set) var commandLogs: [ADBCommandLog] = []

    private var connection: AdbConnection?
    private var cachedKeyPair: KeyPair?
    private var scanTask: Task<Void, Never>?
    private var activeCommandTask: Task<Void, Never>?
    private let recentIPsKey = "saved_adb_recent_ips"

    init() {
        recentIPs = UserDefaults.standard.stringArray(forKey: recentIPsKey) ?? []
        refreshLocalNetworkInfo()
    }

    // MARK: - 1. Nhận diện & Quét mạng nội bộ tùy chỉnh
    func refreshLocalNetworkInfo() {
        if let info = Self.getWiFiIPv4Info() {
            localPhoneIP = info.ip
            detectedSubnet = info.subnet
        } else {
            localPhoneIP = "Không xác định"
        }
    }

    func startNetworkScan(subnetInput: String, port: UInt16 = 5555) {
        stopNetworkScan()

        guard let prefix = Self.normalizeSubnetPrefix(subnetInput) else {
            scanMessage = "Dải mạng không hợp lệ (ví dụ đúng: 192.168.1)"
            return
        }

        isScanning = true
        scanProgress = 0
        discoveredIPs = []
        scanMessage = "Đang quét \(prefix).1 - \(prefix).254 (cổng \(port))..."

        scanTask = Task {
            let totalHosts = 254
            var completed = 0
            let batchSize = 35

            await withTaskGroup(of: String?.self) { group in
                var nextHost = 1

                func enqueueNext() {
                    guard nextHost <= totalHosts, !Task.isCancelled else { return }
                    let hostIP = "\(prefix).\(nextHost)"
                    nextHost += 1
                    group.addTask {
                        let isOpen = await Self.checkTCPPort(host: hostIP, port: port, timeout: 0.45)
                        return isOpen ? hostIP : nil
                    }
                }

                for _ in 0..<batchSize {
                    enqueueNext()
                }

                while let foundIP = await group.next() {
                    if Task.isCancelled { break }
                    completed += 1
                    scanProgress = Double(completed) / Double(totalHosts)

                    if let ip = foundIP {
                        discoveredIPs.append(ip)
                        discoveredIPs.sort {
                            let lastA = Int($0.split(separator: ".").last ?? "0") ?? 0
                            let lastB = Int($1.split(separator: ".").last ?? "0") ?? 0
                            return lastA < lastB
                        }
                    }
                    enqueueNext()
                }
            }

            if !Task.isCancelled {
                isScanning = false
                scanProgress = 1.0
                if discoveredIPs.isEmpty {
                    scanMessage = "Không tìm thấy Box mở cổng \(port) trong dải \(prefix).x. Hãy nhập IP thủ công bên dưới."
                } else {
                    scanMessage = "Tìm thấy \(discoveredIPs.count) thiết bị mở cổng \(port)."
                }
            }
        }
    }

    func stopNetworkScan() {
        scanTask?.cancel()
        scanTask = nil
        if isScanning {
            isScanning = false
            scanMessage = "Đã dừng quét mạng."
        }
    }

    private func saveRecentIP(_ ip: String) {
        var list = recentIPs.filter { $0 != ip }
        list.insert(ip, at: 0)
        if list.count > 5 {
            list = Array(list.prefix(5))
        }
        recentIPs = list
        UserDefaults.standard.set(list, forKey: recentIPsKey)
    }

    // MARK: - 2. Kết nối & Ngắt kết nối ADB (Giữ nguyên logic gốc)
    func connect(ip: String, port: UInt16 = 5555) async {
        let cleanIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanIP.isEmpty else {
            lastError = "Vui lòng nhập địa chỉ IP của Android Box"
            return
        }

        stopNetworkScan()
        status = "Đang tạo khóa ADB..."
        lastError = nil

        do {
            let keyPair: KeyPair
            if let existing = cachedKeyPair {
                keyPair = existing
            } else {
                let generated = try KeyPair.generate()
                cachedKeyPair = generated
                keyPair = generated
            }

            var builder = AdbConnection.Builder()
            builder.setHost(cleanIP)
            builder.setPort(port)
            builder.setKeyPair(keyPair)
            builder.setDeviceName("AndroidBoxManager-iPhone")
            let adb = try builder.build()

            status = "Đang xác thực. Nếu Box hỏi, hãy chọn Allow..."
            let connected = try await adb.connect(timeout: 60, throwOnUnauthorised: false)
            guard connected else {
                status = "Không xác thực được"
                return
            }

            connection = adb
            deviceIP = cleanIP
            isConnected = true
            status = "Đã kết nối ADB"
            saveRecentIP(cleanIP)

            if let model = try? await run("getprop ro.product.model") {
                deviceModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            await refreshStats()
        } catch {
            status = "Kết nối thất bại"
            lastError = error.localizedDescription
            isConnected = false
        }
    }

    func disconnect() async {
        stopCurrentCommand()
        await connection?.close()
        connection = nil
        isConnected = false
        status = "Đã ngắt kết nối"
        deviceIP = ""
        deviceModel = ""
        ramInfo = StorageMetric()
        storageInfo = StorageMetric()
    }

    // MARK: - 3. Chạy lệnh Shell (Giữ nguyên chữ ký hàm gốc + hỗ trợ hủy luồng an toàn)
    func run(_ command: String) async throws -> String {
        guard let connection, isConnected else {
            throw NSError(
                domain: "ADBManager",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Chưa kết nối ADB"]
            )
        }
        let stream = try await connection.open(service: .shell, args: [command])

        return try await withTaskCancellationHandler {
            var output = Data()
            while !(await stream.getIsClosed()) {
                if Task.isCancelled { break }
                do {
                    let chunk = try await stream.read()
                    if chunk.isEmpty { break }
                    output.append(chunk)
                } catch {
                    break
                }
            }
            try? await stream.close()
            if Task.isCancelled && output.isEmpty {
                throw CancellationError()
            }
            return String(data: output, encoding: .utf8) ?? output.base64EncodedString()
        } onCancel: {
            Task {
                try? await stream.close()
            }
        }
    }

    func executeAndLog(_ command: String) async {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        stopCurrentCommand()
        isRunningCommand = true
        let timeStr = Self.currentTimeString()

        let task = Task {
            do {
                let rawResult = try await run(trimmed)
                let cleanedResult = rawResult.trimmingCharacters(in: .whitespacesAndNewlines)
                let displayOutput: String
                if Task.isCancelled {
                    displayOutput = cleanedResult.isEmpty
                        ? "(Đã dừng lệnh theo yêu cầu)"
                        : "\(cleanedResult)\n\n[Đã dừng lệnh]"
                } else {
                    displayOutput = cleanedResult.isEmpty
                        ? "(Lệnh thực thi thành công - không có dữ liệu trả về)"
                        : cleanedResult
                }
                commandLogs.append(
                    ADBCommandLog(time: timeStr, command: trimmed, output: displayOutput, isError: false)
                )
            } catch is CancellationError {
                commandLogs.append(
                    ADBCommandLog(time: timeStr, command: trimmed, output: "(Đã dừng lệnh theo yêu cầu)", isError: false)
                )
            } catch {
                commandLogs.append(
                    ADBCommandLog(time: timeStr, command: trimmed, output: "Lỗi: \(error.localizedDescription)", isError: true)
                )
            }
            isRunningCommand = false
        }

        activeCommandTask = task
        await task.value
    }

    func stopCurrentCommand() {
        activeCommandTask?.cancel()
        activeCommandTask = nil
        isRunningCommand = false
    }

    func clearLogs() {
        commandLogs.removeAll()
    }

    // MARK: - 4. Đọc RAM, Bộ nhớ trong & Dọn dẹp
    func refreshStats() async {
        guard isConnected else { return }

        if let memOutput = try? await run("cat /proc/meminfo") {
            ramInfo = parseMemInfo(memOutput)
        }

        // Dùng định dạng POSIX (-P) để không bị ngắt dòng trên ROM Android TV Box đời cũ
        if let dfData = try? await run("df -kP /data 2>/dev/null || df -k /data") {
            let parsed = parseStorageInfo(dfData)
            if parsed.totalMB > 0 {
                storageInfo = parsed
                return
            }
        }

        if let dfSdcard = try? await run("df -kP /sdcard 2>/dev/null || df -k /sdcard") {
            storageInfo = parseStorageInfo(dfSdcard)
        }
    }

    func cleanBox() async {
        guard isConnected, !isCleaning else { return }
        isCleaning = true
        lastCleanSummary = nil

        await refreshStats()
        let ramBefore = ramInfo.usedMB
        let storageBefore = storageInfo.usedMB

        _ = try? await run("pm trim-caches 999999999999")
        _ = try? await run("am kill-all")
        _ = try? await run("rm -rf /sdcard/Android/data/*/cache/* /data/local/tmp/* 2>/dev/null")

        try? await Task.sleep(nanoseconds: 1_000_000_000)
        await refreshStats()

        let ramFreed = max(ramBefore - ramInfo.usedMB, 0)
        let storageFreed = max(storageBefore - storageInfo.usedMB, 0)

        let summary = String(
            format: "Đã dọn xong: giải phóng %.0f MB RAM và %.0f MB bộ nhớ",
            ramFreed,
            storageFreed
        )
        lastCleanSummary = summary
        commandLogs.append(
            ADBCommandLog(
                time: Self.currentTimeString(),
                command: "[Dọn dẹp hệ thống]",
                output: summary,
                isError: false
            )
        )
        isCleaning = false
    }

    // MARK: - Helpers phân tích thông số & mạng
    private func parseMemInfo(_ text: String) -> StorageMetric {
        var valuesKB: [String: Double] = [:]
        for line in text.components(separatedBy: .newlines) {
            let parts = line.split(separator: ":")
            guard parts.count == 2 else { continue }
            let key = String(parts[0]).trimmingCharacters(in: .whitespaces)
            let numberPart = parts[1]
                .trimmingCharacters(in: .whitespaces)
                .components(separatedBy: .whitespaces)
                .first ?? "0"
            if let val = Double(numberPart) {
                valuesKB[key] = val
            }
        }

        let totalKB = valuesKB["MemTotal"] ?? 0
        let availableKB = valuesKB["MemAvailable"]
            ?? ((valuesKB["MemFree"] ?? 0) + (valuesKB["Cached"] ?? 0) + (valuesKB["Buffers"] ?? 0))
        let usedKB = max(totalKB - availableKB, 0)
        return StorageMetric(usedMB: usedKB / 1024.0, totalMB: totalKB / 1024.0)
    }

    private func parseStorageInfo(_ text: String) -> StorageMetric {
        let lines = text.components(separatedBy: .newlines).dropFirst()
        for line in lines {
            let cols = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let numbers = cols.compactMap { Double($0) }
            if numbers.count >= 3 {
                let totalKB = numbers[0]
                let usedKB = numbers[1]
                return StorageMetric(usedMB: usedKB / 1024.0, totalMB: totalKB / 1024.0)
            }
        }
        return StorageMetric()
    }

    private static func normalizeSubnetPrefix(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let octets = trimmed.split(separator: ".").map(String.init)
        guard octets.count >= 3 else { return nil }
        let firstThree = Array(octets.prefix(3))
        for part in firstThree {
            guard let num = Int(part), (0...255).contains(num) else {
                return nil
            }
        }
        return firstThree.joined(separator: ".")
    }

    private static func getWiFiIPv4Info() -> (ip: String, subnet: String)? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var fallback: (ip: String, subnet: String)?

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            guard addrFamily == UInt8(AF_INET) else { continue }

            let name = String(cString: interface.ifa_name)
            guard name != "lo0" else { continue }

            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                interface.ifa_addr,
                socklen_t(interface.ifa_addr.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            guard result == 0 else { continue }
            let ip = String(cString: hostname)
            let parts = ip.split(separator: ".")
            guard parts.count == 4 else { continue }
            let subnet = parts.prefix(3).joined(separator: ".")

            if name == "en0" {
                return (ip, subnet)
            }
            if fallback == nil {
                fallback = (ip, subnet)
            }
        }
        return fallback
    }

    private nonisolated static func checkTCPPort(host: String, port: UInt16, timeout: TimeInterval) async -> Bool {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return false }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: nwPort)
        let connection = NWConnection(to: endpoint, using: .tcp)

        return await withCheckedContinuation { continuation in
            let queue = DispatchQueue(label: "adb.scan.\(host)")
            var resumed = false
            let lock = NSLock()

            func finish(_ result: Bool) {
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                connection.cancel()
                continuation.resume(returning: result)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(true)
                case .failed, .cancelled:
                    finish(false)
                default:
                    break
                }
            }

            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                finish(false)
            }
        }
    }

    private static func currentTimeString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: Date())
    }
}
