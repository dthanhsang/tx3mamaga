import SwiftUI

struct SettingsView: View {
    var body: some View {
        Form {
            Section("Quyền riêng tư") {
                Label("Dữ liệu lưu trên iPhone", systemImage: "iphone")
                Label("Không gửi dữ liệu lên máy chủ", systemImage: "lock.shield")
            }
            Section("Tương thích") {
                LabeledContent("ADB truyền thống", value: "TCP/IP")
                LabeledContent("Cổng mặc định", value: "5555")
                LabeledContent("Android 11+ pairing", value: "Chưa triển khai")
            }
            Section("Thông tin") {
                Text("Android Box Manager – Local Network Edition")
                Text("Bản nền tảng: quét TCP và lưu thiết bị. ADB protocol/authentication là bước phát triển tiếp theo.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Cài đặt")
    }
}
