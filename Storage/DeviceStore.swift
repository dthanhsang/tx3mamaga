
import Foundation
import SwiftUI
import Combine

@MainActor
final class DeviceStore: ObservableObject {

    @Published var devices: [AndroidDevice] = [] {
        didSet {
            save()
        }
    }

    private let key = "android-box-manager.devices"

    init() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode(
                [AndroidDevice].self,
                from: data
              ) else {
            return
        }

        devices = decoded
    }

    func upsert(_ device: AndroidDevice) {
        if let index = devices.firstIndex(where: {
            $0.ip == device.ip && $0.port == device.port
        }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
    }

    func remove(_ device: AndroidDevice) {
        devices.removeAll {
            $0.id == device.id
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(devices) else {
            return
        }

        UserDefaults.standard.set(data, forKey: key)
    }
}

