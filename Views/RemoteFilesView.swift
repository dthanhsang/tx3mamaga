import SwiftUI

struct RemoteFilesView: View {
    @ObservedObject var adb: ADBManager
    @State private var path = "/sdcard"
    @State private var listing = ""
    @State private var loading = false

    var body: some View {
        List {
            Section("Đường dẫn Android") {
                TextField("Ví dụ /sdcard/Download", text: $path)
                Button("Liệt kê thư mục") { Task { await browse() } }
                if loading { ProgressView() }
            }
            Section("Kết quả ls -la") {
                Text(listing.isEmpty ? "Chưa có dữ liệu." : listing)
                    .font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
            }
            Section {
                Text("Bản này hỗ trợ duyệt thư mục bằng lệnh ls. Tải lên/tải xuống cần bổ sung ADB Sync ở bước tiếp theo.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle("File Manager")
    }

    private func browse() async {
        let safePath = path.replacingOccurrences(of: "'", with: "'\\''")
        loading = true
        defer { loading = false }
        do { listing = try await adb.run("ls -la '\(safePath)'") }
        catch { listing = error.localizedDescription }
    }
}
