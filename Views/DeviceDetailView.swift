import SwiftUI

struct DeviceDetailView: View {
    let device: AndroidDevice
    @StateObject private var adb = ADBManager()

    var body: some View {
        List {
            Section("Thiết bị") {
                LabeledContent("IP", value: device.ip)
                LabeledContent("Cổng", value: "\(device.port)")
                LabeledContent("ADB", value: adb.status)
                if let error = adb.lastError { Text(error).foregroundStyle(.red).font(.footnote) }
                Button("Kết nối ADB") {
                    Task { await adb.connect(ip: device.ip, port: device.port) }
                }.disabled(adb.isConnected)
                Button("Ngắt kết nối", role: .destructive) {
                    Task { await adb.disconnect() }
                }.disabled(!adb.isConnected)
            }
            if adb.isConnected {
                Section("Công cụ") {
                    NavigationLink("ADB Terminal") { TerminalView(adb: adb) }
                    NavigationLink("Quản lý ứng dụng") { AppManagerView(adb: adb) }
                    NavigationLink("Thông tin thiết bị") { DeviceMonitorView(adb: adb) }
                    NavigationLink("Duyệt thư mục") { RemoteFilesView(adb: adb) }
                }
            }
        }.navigationTitle(device.name)
    }
}
