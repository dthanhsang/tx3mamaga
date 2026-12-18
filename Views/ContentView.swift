import SwiftUI
import UIKit

private enum LogFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case commands = "Lệnh"
    case errors = "Lỗi"
    var id: String { rawValue }
}

struct ContentView: View {
    @StateObject private var store = BoxStore()
    @StateObject private var scanner = NetworkScanner()
    @StateObject private var adb = ADBService()
    @State private var command = ""
    @State private var scanPort = "5555"
    @State private var manualHost = ""
    @State private var manualPort = "5555"
    @State private var manualNickname = ""
    @State private var manualError: String?
    @State private var editingBox: AndroidBox?
    @State private var nicknameDraft = ""
    @State private var showAdd = false
    @State private var showRename = false
    @State private var logFilter: LogFilter = .all
    @State private var copiedToast: String?

    private let quickCommands = [
        "getprop ro.product.model",
        "pm list packages -3",
        "ip addr show wlan0",
        "dumpsys battery"
    ]

    private var isConnected: Bool { adb.connectedBox != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    scanCard
                    manualIPCard
                    savedBoxes
                    shortcutsCard
                    terminalCard
                    adbLogCard
                    footer
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("ADB BOX")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        prefillManualIPIfNeeded()
                        showAdd = true
                    } label: { Image(systemName: "plus.circle.fill") }
                }
            }
            .sheet(isPresented: $showAdd) { addBoxSheet }
            .alert("Đổi biệt danh Box", isPresented: $showRename) {
                TextField("Tên thiết bị", text: $nicknameDraft)
                Button("Hủy", role: .cancel) { editingBox = nil }
                Button("Lưu") {
                    if let box = editingBox { store.rename(box, to: nicknameDraft) }
                    editingBox = nil
                }
            } message: { Text("Biệt danh chỉ lưu trên iPhone.") }
            .onAppear {
                prefillManualIPIfNeeded()
                if adb.logs.isEmpty {
                    let netNote = scanner.detectedLocalIP.map { "IP iPhone: \($0) (dải \(scanner.subnetPrefix).x)" } ?? "Không đọc được IP Wi-Fi, dùng mặc định \(scanner.subnetPrefix).x"
                    adb.log(.info, "Ứng dụng sẵn sàng. \(netNote).")
                }
            }
            .onChange(of: scanner.subnetPrefix) { _ in
                prefillManualIPIfNeeded()
            }
            .overlay(alignment: .bottom) {
                if let copiedToast {
                    Text(copiedToast)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 14)
                        .transition(.opacity)
                }
            }
        }
        .tint(.blue)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ANDROID BOX CONTROLLER").font(.caption.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                    Text("Quản lý ADB trong mạng LAN").font(.title2.bold())
                }
                Spacer()
                Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 30, weight: .semibold)).foregroundStyle(.blue)
            }
            HStack(spacing: 8) {
                Circle().fill(isConnected ? .green : .orange).frame(width: 8, height: 8)
                Text(adb.statusText).font(.subheadline.weight(.medium))
                Spacer()
                if isConnected {
                    Button("Ngắt kết nối") { Task { await adb.disconnect() } }
                        .font(.caption.weight(.semibold)).foregroundStyle(.red)
                }
            }
            .padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            if let error = adb.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var scanCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle(
                    "Tìm Android Box",
                    subtitle: scanner.detectedLocalIP.map { "IP iPhone hiện tại: \($0)" } ?? "Quét các địa chỉ trong subnet Wi-Fi hiện tại"
                )
                Spacer()
                Button {
                    scanner.refreshLocalNetwork()
                    manualHost = scanner.defaultManualIPPrefix
                    adb.log(.info, "Làm mới dải mạng theo modem: \(scanner.subnetPrefix).x")
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Nhận lại dải IP theo modem")
            }
            HStack(spacing: 8) {
                Image(systemName: "network").foregroundStyle(.secondary)
                TextField("192.168.1", text: $scanner.subnetPrefix)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.numbersAndPunctuation)
                Text(".1–254 :").font(.caption).foregroundStyle(.secondary)
                TextField("5555", text: $scanPort)
                    .keyboardType(.numberPad)
                    .frame(width: 58)
                    .multilineTextAlignment(.trailing)
                    .font(.body.monospaced())
            }
            .padding(12).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            HStack {
                if scanner.isScanning {
                    Button(role: .destructive) {
                        scanner.stop()
                        adb.log(.warning, "Người dùng đã dừng quét mạng LAN.")
                    } label: {
                        Label("Dừng quét", systemImage: "stop.fill").frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered)
                } else {
                    Button {
                        let port = UInt16(scanPort) ?? 5555
                        adb.log(.info, "Bắt đầu quét LAN dải \(scanner.subnetPrefix).1–254 cổng \(port)")
                        scanner.scan(port: port)
                    } label: {
                        Label("Quét mạng LAN", systemImage: "dot.radiowaves.left.and.right").frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent)
                }
                Button {
                    prefillManualIPIfNeeded()
                    showAdd = true
                } label: { Image(systemName: "plus") }
                    .buttonStyle(.bordered).accessibilityLabel("Thêm IP thủ công")
            }
            if scanner.isScanning || scanner.progress > 0 {
                ProgressView(value: scanner.progress)
            }
            Text(scanner.message).font(.footnote).foregroundStyle(.secondary)
            if !scanner.results.isEmpty {
                Divider()
                ForEach(scanner.results) { result in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(result.host).font(.body.monospaced().weight(.semibold))
                            Text("TCP \(result.port) đang mở · cần xác minh ADB").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Lưu & kết nối") { addAndConnect(host: result.host, port: result.port) }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                    }
                }
            }
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.quaternary))
    }

    private var manualIPCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(
                "Nhập IP thủ công",
                subtitle: scanner.didFinishScan && scanner.results.isEmpty
                    ? "Không quét được Box trong LAN — nhập IP theo dải modem để kết nối"
                    : "IP mặc định tự điền theo dải modem (\(scanner.defaultManualIPPrefix)x)"
            )
            HStack(spacing: 8) {
                TextField("\(scanner.defaultManualIPPrefix)100", text: $manualHost)
                    .font(.body.monospaced())
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                Text(":").font(.body.monospaced().weight(.bold)).foregroundStyle(.secondary)
                TextField("5555", text: $manualPort)
                    .font(.body.monospaced())
                    .keyboardType(.numberPad)
                    .frame(width: 68)
                    .multilineTextAlignment(.center)
                    .padding(10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            }
            HStack(spacing: 8) {
                TextField("Biệt danh (tùy chọn)", text: $manualNickname)
                    .padding(10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                Button {
                    connectManualIP()
                } label: {
                    Label("Kết nối", systemImage: "link")
                }
                .buttonStyle(.borderedProminent)
                .disabled(adb.isConnecting)
            }
            if let manualError {
                Text(manualError).font(.caption).foregroundStyle(.red)
            }
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.quaternary))
    }

    private var savedBoxes: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Android Box đã lưu", subtitle: "Đặt biệt danh riêng cho từng thiết bị")
            if store.boxes.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tv").font(.system(size: 30)).foregroundStyle(.secondary)
                    Text("Chưa có Box nào").font(.subheadline.weight(.semibold))
                    Text("Quét mạng LAN hoặc nhập IP theo dải modem ở mục trên.").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).padding(.vertical, 18)
            } else {
                ForEach(store.boxes) { box in
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 12).fill(Color.blue.opacity(0.12)).frame(width: 44, height: 44)
                            .overlay(Image(systemName: "tv.fill").foregroundStyle(.blue))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(box.nickname).font(.subheadline.weight(.semibold))
                            Text(box.address).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Menu {
                            Button { Task { await adb.connect(to: box) } } label: { Label("Kết nối", systemImage: "link") }
                            Button { editingBox = box; nicknameDraft = box.nickname; showRename = true } label: { Label("Đổi biệt danh", systemImage: "pencil") }
                            Button(role: .destructive) { store.remove(box) } label: { Label("Xóa", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle").font(.title3).padding(6) }
                        if adb.connectedBox?.id == box.id {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                    .padding(10).background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.quaternary))
    }

    private var shortcutsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(
                "Phím tắt ADB",
                subtitle: isConnected
                    ? "Đã kết nối \(adb.connectedBox?.address ?? "") — sẽ bỏ qua B1 và chạy thẳng B2"
                    : "Chưa kết nối — sẽ chạy B1 (adb connect IP) rồi tới B2"
            )
            Button {
                triggerMuteYouTubeReading()
            } label: {
                HStack(spacing: 10) {
                    if adb.isConnecting || adb.isExecuting {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "speaker.slash.fill")
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tắt tiếng Youtube đọc")
                            .font(.subheadline.weight(.semibold))
                        Text(isConnected ? "Bỏ qua B1 · chạy B2 tắt TopAppMonitorAccessibilityService" : "B1: adb connect IP · B2: tắt dịch vụ trợ năng")
                            .font(.caption2)
                            .opacity(0.88)
                    }
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.bold))
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(adb.isConnecting || adb.isExecuting)
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.quaternary))
    }

    private var terminalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(
                "ADB Command",
                subtitle: adb.connectedBox.map { "Đã kết nối \($0.nickname) — nhập lệnh shell bên dưới" } ?? "Kết nối ADB thành công mới có thể nhập lệnh"
            )
            if !isConnected {
                Label("Chưa kết nối Android Box nên khung nhập lệnh đang bị khóa.", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickCommands, id: \.self) { sample in
                        Button(sample) { command = sample }
                            .font(.caption.monospaced())
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(!isConnected || adb.isExecuting)
                    }
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(
                    isConnected ? "Ví dụ: getprop ro.product.model" : "Kết nối ADB để mở khóa nhập lệnh",
                    text: $command,
                    axis: .vertical
                )
                .font(.system(.body, design: .monospaced)).lineLimit(2...5)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(11)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                .disabled(!isConnected || adb.isExecuting)
                .onSubmit { sendCommand() }

                Button { sendCommand() } label: {
                    if adb.isExecuting { ProgressView().frame(width: 42, height: 42) }
                    else { Image(systemName: "paperplane.fill").frame(width: 42, height: 42) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isConnected || adb.isExecuting || command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .opacity(isConnected ? 1.0 : 0.55)

            Text("Có thể nhập lệnh shell trực tiếp hoặc dạng `adb shell getprop ro.product.model`.")
                .font(.caption).foregroundStyle(.secondary)
            if !adb.commandHistory.isEmpty {
                HStack {
                    Text("LỊCH SỬ LỆNH").font(.caption2.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                    Spacer()
                    Button("Xóa lịch sử") { adb.commandHistory.removeAll() }.font(.caption)
                }
                ForEach(adb.commandHistory) { entry in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text("$ \(entry.command)").font(.caption.monospaced().weight(.semibold)).lineLimit(3)
                            Spacer()
                            Text("\(entry.durationMs) ms").font(.caption2.monospaced()).foregroundStyle(.secondary)
                            Image(systemName: entry.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(entry.succeeded ? .green : .red)
                        }
                        Text(entry.output).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10).background(Color.black.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.vertical, 5)
                    Divider()
                }
            }
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.quaternary))
    }

    private var adbLogCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle("LogADB", subtitle: "Theo dõi chi tiết lệnh đã gửi, kết nối và lỗi")
                Spacer()
                Button {
                    UIPasteboard.general.string = adb.exportLogsText()
                    showToast("Đã sao chép LogADB")
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(adb.logs.isEmpty)
                .accessibilityLabel("Sao chép LogADB")
                Button(role: .destructive) {
                    adb.clearLogs()
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel("Xóa LogADB")
            }

            Picker("Lọc log", selection: $logFilter) {
                ForEach(LogFilter.allCases) { filter in
                    Text(filter.rawValue).tag(filter)
                }
            }
            .pickerStyle(.segmented)

            let items = filteredLogs
            if items.isEmpty {
                Text("Chưa có log nào phù hợp.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(items) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(entry.formattedTime)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                    Text(entry.level.rawValue)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(color(for: entry.level).opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
                                        .foregroundStyle(color(for: entry.level))
                                    if let cmd = entry.command, !cmd.isEmpty {
                                        Text("$ \(cmd)")
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .lineLimit(1)
                                    }
                                }
                                Text(entry.message)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(entry.level == .error ? .red : .primary)
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 240)
                .padding(10)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(.quaternary))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Điều kiện kết nối", systemImage: "info.circle.fill").font(.caption.weight(.semibold))
            Text("Android Box phải bật Wireless debugging hoặc ADB TCP/IP và cho phép khóa RSA của ứng dụng. Quét cổng chỉ tìm host đang mở cổng; ứng dụng xác minh ADB thực sự ở bước kết nối.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }

    private var addBoxSheet: some View {
        NavigationStack {
            Form {
                Section("Thông tin Android Box") {
                    TextField("Biệt danh (ví dụ: Phòng khách)", text: $manualNickname)
                    TextField("\(scanner.defaultManualIPPrefix)100", text: $manualHost)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Cổng ADB", text: $manualPort).keyboardType(.numberPad)
                }
                if let manualError {
                    Section {
                        Text(manualError).font(.footnote).foregroundStyle(.red)
                    }
                }
                Section {
                    Text("IP mặc định được điền theo dải mạng modem (\(scanner.defaultManualIPPrefix)x). Cổng mặc định là 5555.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Thêm Android Box")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hủy") { showAdd = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu & kết nối") {
                        if connectManualIP() {
                            showAdd = false
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var filteredLogs: [ADBLogEntry] {
        switch logFilter {
        case .all: return adb.logs
        case .commands: return adb.logs.filter { $0.level == .command || $0.level == .output }
        case .errors: return adb.logs.filter { $0.level == .error || $0.level == .warning }
        }
    }

    private func color(for level: ADBLogLevel) -> Color {
        switch level {
        case .info: return .blue
        case .command: return .purple
        case .output: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }

    private func sectionTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.headline)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func prefillManualIPIfNeeded() {
        let trimmed = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || (trimmed.hasSuffix(".") && !NetworkScanner.isValidIPv4(trimmed)) {
            manualHost = scanner.defaultManualIPPrefix
        }
    }

    private func resolveShortcutTargetBox() -> AndroidBox? {
        let cleanHost = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if NetworkScanner.isValidIPv4(cleanHost),
           let port = UInt16(manualPort.trimmingCharacters(in: .whitespacesAndNewlines)),
           port > 0 {
            let existing = store.boxes.first { $0.host == cleanHost && $0.port == port }
            let name = existing?.nickname ?? (manualNickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Android Box \(store.boxes.count + 1)" : manualNickname.trimmingCharacters(in: .whitespacesAndNewlines))
            let box = AndroidBox(nickname: name, host: cleanHost, port: port)
            store.upsert(box)
            return box
        }
        return store.boxes.first
    }

    private func triggerMuteYouTubeReading() {
        let target = isConnected ? nil : resolveShortcutTargetBox()
        Task { await adb.runMuteYouTubeReading(targetBox: target) }
    }

    @discardableResult
    private func connectManualIP() -> Bool {
        let cleanHost = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard NetworkScanner.isValidIPv4(cleanHost) else {
            let msg = "Địa chỉ IP không hợp lệ. Ví dụ: \(scanner.defaultManualIPPrefix)100"
            manualError = msg
            adb.log(.error, msg)
            return false
        }
        guard let port = UInt16(manualPort.trimmingCharacters(in: .whitespacesAndNewlines)), port > 0 else {
            let msg = "Cổng ADB phải từ 1 đến 65535."
            manualError = msg
            adb.log(.error, msg)
            return false
        }
        manualError = nil
        addAndConnect(host: cleanHost, port: port, nickname: manualNickname)
        return true
    }

    private func addAndConnect(host: String, port: UInt16, nickname: String? = nil) {
        let cleanHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = store.boxes.first { $0.host == cleanHost && $0.port == port }
        let requestedName = nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let finalName = requestedName.isEmpty ? (existing?.nickname ?? "Android Box \(store.boxes.count + 1)") : requestedName
        let box = AndroidBox(nickname: finalName, host: cleanHost, port: port)
        store.upsert(box)
        adb.log(.info, "Lưu & kết nối tới \(cleanHost):\(port) (\(finalName))")
        Task { await adb.connect(to: box) }
        manualNickname = ""
        manualHost = scanner.defaultManualIPPrefix
    }

    private func sendCommand() {
        guard isConnected else { return }
        let value = command
        command = ""
        Task { await adb.execute(value) }
    }

    private func showToast(_ text: String) {
        withAnimation { copiedToast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            await MainActor.run {
                withAnimation { copiedToast = nil }
            }
        }
    }
}
