import Foundation
import Combine
import Network
import Darwin

struct ScanResult: Identifiable, Hashable {
    let id = UUID()
    let host: String
    let port: UInt16
}

struct LocalNetworkInfo {
    let ipAddress: String
    let subnetPrefix: String
}

@MainActor
final class NetworkScanner: ObservableObject {
    @Published private(set) var results: [ScanResult] = []
    @Published private(set) var isScanning = false
    @Published private(set) var progress = 0.0
    @Published private(set) var message = "Sẵn sàng quét mạng LAN"
    @Published private(set) var didFinishScan = false
    @Published private(set) var detectedLocalIP: String?
    @Published var subnetPrefix: String
    private var scanTask: Task<Void, Never>?

    init() {
        let info = Self.detectLocalNetwork()
        self.detectedLocalIP = info?.ipAddress
        self.subnetPrefix = info?.subnetPrefix ?? "192.168.1"
    }

    var defaultManualIPPrefix: String {
        let clean = Self.normalizePrefix(subnetPrefix)
        return Self.validPrefix(clean) ? "\(clean)." : "192.168.1."
    }

    func refreshLocalNetwork() {
        let info = Self.detectLocalNetwork()
        detectedLocalIP = info?.ipAddress
        if let prefix = info?.subnetPrefix {
            subnetPrefix = prefix
        }
    }

    func scan(port: UInt16 = 5555) {
        stop()
        let cleanPrefix = Self.normalizePrefix(subnetPrefix)
        guard Self.validPrefix(cleanPrefix) else {
            message = "Dải mạng không hợp lệ. Ví dụ: 192.168.1"
            return
        }
        guard port > 0 else {
            message = "Cổng ADB phải từ 1 đến 65535."
            return
        }
        subnetPrefix = cleanPrefix
        results = []
        progress = 0
        didFinishScan = false
        isScanning = true
        message = "Đang kiểm tra \(cleanPrefix).1–254, cổng \(port)…"

        scanTask = Task {
            let hosts = (1...254).map { "\(cleanPrefix).\($0)" }
            var completed = 0
            await withTaskGroup(of: String?.self) { group in
                var index = 0
                let concurrency = 32
                func enqueue() {
                    guard index < hosts.count else { return }
                    let host = hosts[index]
                    index += 1
                    group.addTask { await Self.probe(host: host, port: port) ? host : nil }
                }
                for _ in 0..<concurrency { enqueue() }
                while let found = await group.next() {
                    if Task.isCancelled { break }
                    completed += 1
                    progress = Double(completed) / Double(hosts.count)
                    if let found, !results.contains(where: { $0.host == found }) {
                        results.append(ScanResult(host: found, port: port))
                        results.sort { Self.ipNumber($0.host) < Self.ipNumber($1.host) }
                    }
                    enqueue()
                }
            }
            if !Task.isCancelled {
                isScanning = false
                didFinishScan = true
                progress = 1
                message = results.isEmpty
                    ? "Không tìm thấy thiết bị mở cổng \(port) trong dải \(cleanPrefix).x. Bạn có thể nhập IP thủ công bên dưới."
                    : "Tìm thấy \(results.count) địa chỉ mở cổng TCP \(port). Hãy kết nối để xác minh ADB."
            }
        }
    }

    func stop() {
        scanTask?.cancel()
        scanTask = nil
        if isScanning {
            isScanning = false
            message = "Đã dừng quét."
        }
    }

    nonisolated private static func probe(host: String, port: UInt16) async -> Bool {
        guard port > 0, let nwPort = NWEndpoint.Port(rawValue: port) else { return false }
        return await withCheckedContinuation { continuation in
            let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
            let queue = DispatchQueue(label: "adbbox.probe.\(host).\(port)")
            let lock = NSLock()
            var finished = false
            func finish(_ value: Bool) {
                lock.lock()
                let shouldFinish = !finished
                finished = true
                lock.unlock()
                guard shouldFinish else { return }
                connection.cancel()
                continuation.resume(returning: value)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: finish(true)
                case .failed, .cancelled: finish(false)
                default: break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 0.9) { finish(false) }
        }
    }

    static func detectLocalNetwork() -> LocalNetworkInfo? {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return nil }
        defer { freeifaddrs(interfaces) }

        var fallback: LocalNetworkInfo?
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = pointer.pointee
            guard let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: interface.ifa_name)
            let flags = Int32(interface.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }

            let ipv4 = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var addr = ipv4
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            let ip = buffer.withUnsafeMutableBufferPointer { output in
                withUnsafePointer(to: &addr) { pointer in
                    inet_ntop(AF_INET, pointer, output.baseAddress, socklen_t(INET_ADDRSTRLEN))
                }
            }.map { String(cString: $0) } ?? ""

            guard !ip.isEmpty, !ip.hasPrefix("127."), !ip.hasPrefix("169.254.") else { continue }
            let parts = ip.split(separator: ".")
            guard parts.count == 4 else { continue }
            let info = LocalNetworkInfo(ipAddress: ip, subnetPrefix: parts.prefix(3).joined(separator: "."))
            if name == "en0" {
                return info
            }
            if fallback == nil && (name.hasPrefix("en") || name.hasPrefix("bridge")) {
                fallback = info
            }
        }
        return fallback
    }

    static func detectLocalSubnet() -> String? {
        detectLocalNetwork()?.subnetPrefix
    }

    static func normalizePrefix(_ value: String) -> String {
        var clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        while clean.hasSuffix(".") { clean.removeLast() }
        return clean
    }

    nonisolated static func validPrefix(_ value: String) -> Bool {
        let parts = value.split(separator: ".")
        return parts.count == 3 && parts.allSatisfy { part in
            guard let n = Int(part) else { return false }
            return (0...255).contains(n)
        }
    }

    nonisolated static func isValidIPv4(_ value: String) -> Bool {
        let parts = value.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { part in
            guard !part.isEmpty, let n = Int(part) else { return false }
            return (0...255).contains(n)
        }
    }

    nonisolated private static func ipNumber(_ host: String) -> Int {
        host.split(separator: ".").reduce(0) { ($0 << 8) + (Int($1) ?? 0) }
    }
}
