import SwiftUI

struct DashboardView: View {
    @StateObject private var adb = ADBManager()
    @State private var subnetInput = "192.168.1"
    @State private var ipInput = ""
    @State private var portInput = "5555"
    @State private var commandInput = "getprop ro.product.model"

    private let quickCommands = [
        ("Tên Box", "getprop ro.product.model"),
        ("Android", "getprop ro.build.version.release"),
        ("IP Wi-Fi", "ip addr show wlan0 | grep inet"),
        ("Độ phân giải", "wm size"),
        ("Khởi động lại", "reboot")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    connectionSection
                    hardwareStatsSection
                    terminalSection
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("ABD BOX")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                subnetInput = adb.detectedSubnet
                if ipInput.isEmpty {
                    ipInput = adb.recentIPs.first ?? "\(adb.detectedSubnet)."
                }
            }
        }
    }

    // MARK: - 1. Khung Mạng nội bộ (Sửa dải IP + Quét + Nhập IP thủ công)
    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle()
                    .fill(adb.isConnected ? Color.green : Color.red)
                    .frame(width: 10, height: 10)
                Text(adb.deviceModel.isEmpty ? adb.status : "\(adb.status) • \(adb.deviceModel)")
                    .font(.subheadline.weight(.medium))
                Spacer()
                if !adb.localPhoneIP.isEmpty {
                    Text("iPhone: \(adb.localPhoneIP)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            // Tùy chỉnh dải mạng nội bộ & Quét tự động
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Dải mạng nội bộ (có thể sửa)")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button {
                        adb.refreshLocalNetworkInfo()
                        subnetInput = adb.detectedSubnet
                    } label: {
                        Label("Lấy theo Wi-Fi", systemImage: "wifi")
                            .font(.caption2)
                    }
                    .disabled(adb.isConnected || adb.isScanning)
                }

                HStack(spacing: 8) {
                    TextField("VD: 192.168.1", text: $subnetInput)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.decimalPad)
                        .disabled(adb.isConnected || adb.isScanning)

                    Button(adb.isScanning ? "Dừng" : "Quét mạng") {
                        if adb.isScanning {
                            adb.stopNetworkScan()
                        } else {
                            let port = UInt16(portInput) ?? 5555
                            adb.startNetworkScan(subnetInput: subnetInput, port: port)
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(adb.isScanning ? .orange : .blue)
                    .disabled(adb.isConnected)
                }

                if adb.isScanning {
                    ProgressView(value: adb.scanProgress)
                        .tint(.blue)
                }

                if let scanMsg = adb.scanMessage {
                    Text(scanMsg)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                if !adb.discoveredIPs.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(adb.discoveredIPs, id: \.self) { foundIP in
                                Button {
                                    ipInput = foundIP
                                    let port = UInt16(portInput) ?? 5555
                                    Task { await adb.connect(ip: foundIP, port: port) }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "tv")
                                        Text(foundIP)
                                    }
                                    .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                                .disabled(adb.isConnected)
                            }
                        }
                    }
                }
            }

            Divider()

            // Kết nối IP thủ công
            VStack(alignment: .leading, spacing: 8) {
                Text("Kết nối IP thủ công")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)

                HStack(spacing: 8) {
                    TextField("Nhập IP Box (vd: 192.168.1.50)", text: $ipInput)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.decimalPad)
                        .disabled(adb.isConnected)

                    TextField("Port", text: $portInput)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 70)
                        .disabled(adb.isConnected)

                    Button(adb.isConnected ? "Ngắt" : "Kết nối") {
                        Task {
                            if adb.isConnected {
                                await adb.disconnect()
                            } else {
                                let port = UInt16(portInput) ?? 5555
                                await adb.connect(ip: ipInput, port: port)
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(adb.isConnected ? .red : .blue)
                }

                if !adb.recentIPs.isEmpty && !adb.isConnected {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text("Gần đây:")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            ForEach(adb.recentIPs, id: \.self) { savedIP in
                                Button(savedIP) {
                                    ipInput = savedIP
                                }
                                .font(.caption2)
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }

            if let error = adb.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    // MARK: - 2. Khung RAM, Bộ nhớ trong & Dọn dẹp
    private var hardwareStatsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Tài nguyên hệ thống")
                    .font(.headline)
                Spacer()
                Button {
                    Task { await adb.refreshStats() }
                } label: {
                    Label("Làm mới", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                }
                .disabled(!adb.isConnected)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("RAM")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Text("\(adb.ramInfo.usedText) / \(adb.ramInfo.totalText) (Trống \(adb.ramInfo.freeText))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                ProgressView(value: adb.ramInfo.progress)
                    .tint(adb.ramInfo.progress > 0.85 ? .red : .blue)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Bộ nhớ trong")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    Text("\(adb.storageInfo.usedText) / \(adb.storageInfo.totalText) (Trống \(adb.storageInfo.freeText))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                ProgressView(value: adb.storageInfo.progress)
                    .tint(adb.storageInfo.progress > 0.85 ? .orange : .green)
            }

            Button {
                Task { await adb.cleanBox() }
            } label: {
                HStack {
                    if adb.isCleaning {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text(adb.isCleaning ? "Đang dọn dẹp..." : "Dọn dẹp RAM & Bộ nhớ đệm")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(!adb.isConnected || adb.isCleaning)

            if let cleanSummary = adb.lastCleanSummary {
                Text(cleanSummary)
                    .font(.caption.weight(.medium))
                    .foregroundColor(.green)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }

    // MARK: - 3. Khung gửi lệnh ADB & Hiển thị kết quả
    private var terminalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Lệnh ADB & Kết quả")
                    .font(.headline)
                if adb.isRunningCommand {
                    ProgressView()
                        .scaleEffect(0.8)
                }
                Spacer()
                if !adb.commandLogs.isEmpty {
                    Button("Xóa log") {
                        adb.clearLogs()
                    }
                    .font(.caption)
                    .foregroundColor(.red)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickCommands, id: \.1) { title, cmd in
                        Button(title) {
                            commandInput = cmd
                            Task { await adb.executeAndLog(cmd) }
                        }
                        .font(.caption.weight(.medium))
                        .buttonStyle(.bordered)
                        .disabled(!adb.isConnected || adb.isRunningCommand)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("Nhập lệnh shell (vd: ps -A)", text: $commandInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.subheadline, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .disabled(!adb.isConnected)

                if adb.isRunningCommand {
                    Button("Dừng") {
                        adb.stopCurrentCommand()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                } else {
                    Button("Gửi") {
                        let cmd = commandInput
                        Task { await adb.executeAndLog(cmd) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!adb.isConnected || commandInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if adb.commandLogs.isEmpty {
                            Text("Chưa có kết quả lệnh nào. Hãy kết nối Box và bấm Gửi lệnh.")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.gray)
                        } else {
                            ForEach(adb.commandLogs) { log in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("[\(log.time)] $ \(log.command)")
                                            .font(.system(.caption, design: .monospaced).bold())
                                            .foregroundColor(.green)
                                        Spacer()
                                        Button {
                                            UIPasteboard.general.string = log.output
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                                .font(.caption2)
                                                .foregroundColor(.gray)
                                        }
                                    }

                                    Text(log.output)
                                        .font(.system(.caption, design: .monospaced))
                                        .foregroundColor(log.isError ? .red : .white)
                                        .textSelection(.enabled)
                                }
                                .id(log.id)
                                Divider().background(Color.gray.opacity(0.3))
                            }
                        }
                    }
                    .padding(10)
                }
                .frame(minHeight: 220, maxHeight: 340)
                .background(Color.black.opacity(0.9))
                .cornerRadius(8)
                .onChange(of: adb.commandLogs.count) { _, _ in
                    if let lastID = adb.commandLogs.last?.id {
                        withAnimation {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(12)
    }
}
