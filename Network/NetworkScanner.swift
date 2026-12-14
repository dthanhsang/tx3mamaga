import Foundation
import Network
import Combine

/// Scans a user-supplied IPv4 /24 subnet for the traditional ADB TCP port.
/// iOS Local Network permission is required. This is a TCP reachability scan,
/// not proof that the remote service is ADB.
final class NetworkScanner: ObservableObject {
    @Published private(set) var results: [AndroidDevice] = []
    @Published private(set) var progress: Double = 0
    @Published private(set) var isScanning = false

    private let queue = DispatchQueue(label: "adb.scanner", attributes: .concurrent)

    func scan(subnet: String, port: UInt16 = 5555) {
        let parts = subnet.split(separator: ".")
        guard parts.count == 3,
              parts.allSatisfy({ UInt8($0) != nil }) else { return }

        let prefix = parts.joined(separator: ".")
        DispatchQueue.main.async {
            self.results = []
            self.progress = 0
            self.isScanning = true
        }

        let group = DispatchGroup()
        let lock = NSLock()
        var found: [AndroidDevice] = []
        let total = 254
        for host in 1...254 {
            group.enter()
            let ip = "\(prefix).\(host)"
            check(ip: ip, port: port) { reachable in
                if reachable {
                    lock.lock()
                    found.append(AndroidDevice(ip: ip, port: port))
                    lock.unlock()
                }
                DispatchQueue.main.async {
                    self.progress += 1.0 / Double(total)
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            self.results = found.sorted { $0.ip < $1.ip }
            self.isScanning = false
        }
    }

    private func check(ip: String, port: UInt16, completion: @escaping (Bool) -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            completion(false); return
        }
        let connection = NWConnection(host: NWEndpoint.Host(ip), port: nwPort, using: .tcp)
        let lock = NSLock()
        var finished = false
        func finish(_ value: Bool) {
            lock.lock()
            let shouldCall = !finished
            finished = true
            lock.unlock()
            if shouldCall {
                connection.cancel()
                completion(value)
            }
        }
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready: finish(true)
            case .failed, .cancelled: finish(false)
            default: break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 1.2) { finish(false) }
    }
}
