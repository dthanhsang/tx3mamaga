import SwiftUI

struct AppManagerView: View {
    @ObservedObject var adb: ADBManager
    @State private var packages: [String] = []
    @State private var filter = ""
    @State private var message = ""
    @State private var loading = false
    private var filtered: [String] {
        filter.isEmpty ? packages : packages.filter { $0.localizedCaseInsensitiveContains(filter) }
    }

    var body: some View {
        List {
            Section {
                TextField("Tìm package", text: $filter)
                Button("Tải danh sách ứng dụng") { Task { await loadPackages() } }
                if loading { ProgressView() }
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
            Section("Packages (\(filtered.count))") {
                ForEach(filtered, id: \.self) { Text($0).font(.system(.footnote, design: .monospaced)).textSelection(.enabled) }
            }
        }.navigationTitle("Ứng dụng")
    }

    private func loadPackages() async {
        loading = true
        defer { loading = false }
        do {
            let result = try await adb.run("pm list packages")
            packages = result.split(whereSeparator: \.isNewline)
                .map { $0.replacingOccurrences(of: "package:", with: "") }
                .filter { !$0.isEmpty }.sorted()
            message = "Đã đọc \(packages.count) package."
        } catch { message = error.localizedDescription }
    }
}
