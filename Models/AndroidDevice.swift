import Foundation

struct AndroidDevice: Identifiable, Codable, Hashable {
    var id: String { ip }
    let ip: String
    var port: UInt16 = 5555
    var name: String = "Android Box"
    var model: String = "Unknown"
    var androidVersion: String = "Unknown"
    var state: DeviceState = .discovered
    var lastSeen: Date = .now

    enum DeviceState: String, Codable {
        case discovered = "Found"
        case connected = "Connected"
        case offline = "Offline"
    }
}
