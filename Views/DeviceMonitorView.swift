import SwiftUI

struct DeviceMonitorView: View {
    @ObservedObject var adb: ADBManager
    @State private var info = ""
    @State private var loading = false

    var body: some View {
        List {
            Section {
                Button("Làm mới thông tin") { Task { await refresh() } }
                if loading { ProgressView() }
            }
            Section("Thông tin hệ thống") {
                Text(info.isEmpty ? "Chưa tải thông tin." : info)
                    .font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
            }
        }.navigationTitle("Device Monitor")
    }

    private func refresh() async {
        loading = true
        defer { loading = false }
        let command = "echo MODEL; getprop ro.product.model; echo BRAND; getprop ro.product.brand; echo ANDROID; getprop ro.build.version.release; echo SDK; getprop ro.build.version.sdk; echo CPU; getprop ro.product.cpu.abi; echo MEMORY; cat /proc/meminfo | head -8; echo STORAGE; df -h /data /sdcard; echo UPTIME; cat /proc/uptime"
        do { info = try await adb.run(command) }
        catch { info = error.localizedDescription }
    }
}
