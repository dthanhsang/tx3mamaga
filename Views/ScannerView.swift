import SwiftUI

struct ScannerView: View {
    @EnvironmentObject private var store: DeviceStore
    @StateObject private var scanner = NetworkScanner()
    @State private var subnet = "192.168.0"
    @State private var port = "5555"

    var body: some View {
        Form {
            Section("Mạng nội bộ") {
                TextField("Ba octet đầu, ví dụ 192.168.0", text: $subnet)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Cổng ADB", text: $port).keyboardType(.numberPad)
                Button {
                    guard let p = UInt16(port) else { return }
                    scanner.scan(subnet: subnet, port: p)
                } label: {
                    Label(scanner.isScanning ? "Đang quét..." : "Quét mạng",
                          systemImage: "dot.radiowaves.left.and.right")
                }
                .disabled(scanner.isScanning)
                if scanner.isScanning {
                    ProgressView(value: scanner.progress)
                    Text("\(Int(scanner.progress * 100))%").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Thiết bị có cổng TCP mở") {
                if scanner.results.isEmpty && !scanner.isScanning {
                    Text("Chưa có kết quả. Hãy kiểm tra subnet và cổng.")
                        .foregroundStyle(.secondary)
                }
                ForEach(scanner.results) { device in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(device.ip).font(.headline)
                            Text("TCP \(device.port) phản hồi – chưa xác nhận ADB")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Lưu") { store.upsert(device) }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .navigationTitle("Quét thiết bị")
    }
}
