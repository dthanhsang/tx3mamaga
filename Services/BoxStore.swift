import Foundation
import Combine
import SwiftUI

@MainActor
final class BoxStore: ObservableObject {
    @Published private(set) var boxes: [AndroidBox] = []
    private let key = "adbbox.saved-boxes.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([AndroidBox].self, from: data) {
            boxes = decoded
        }
    }

    func upsert(_ box: AndroidBox) {
        if let index = boxes.firstIndex(where: { $0.host == box.host && $0.port == box.port }) {
            var updated = box
            updated.id = boxes[index].id
            boxes[index] = updated
        } else {
            boxes.append(box)
        }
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

    private func persist() {
        guard let data = try? JSONEncoder().encode(boxes) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
