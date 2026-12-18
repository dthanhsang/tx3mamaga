import SwiftUI
import UIKit

private enum DockTab: String, CaseIterable, Identifiable {
    case connect = "Kết nối"
    case command = "Lệnh"
    case logs = "LogADB"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .connect: return "dot.radiowaves.left.and.right"
        case .command: return "terminal.fill"
        case .logs: return "doc.text.magnifyingglass"
        }
    }
}

private enum LogFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case commands = "Lệnh"
    case outputs = "Phản hồi"
    case errors = "Lỗi"

    var id: String { rawValue }
}

private enum FBTheme {
    static let canvas = Color(red: 0.941, green: 0.949, blue: 0.961)      // #F0F2F5
    static let card = Color.white                                        // #FFFFFF
    static let border = Color(red: 0.894, green: 0.902, blue: 0.922)     // #E4E6EB
    static let inputBg = Color(red: 0.941, green: 0.949, blue: 0.961)    // #F0F2F5
    static let blue = Color(red: 0.094, green: 0.467, blue: 0.949)       // #1877F2
    static let blueSoft = Color(red: 0.906, green: 0.953, blue: 1.0)     // #E7F3FF
    static let green = Color(red: 0.192, green: 0.635, blue: 0.298)      // #31A24C
    static let greenSoft = Color(red: 0.902, green: 0.961, blue: 0.914)
    static let red = Color(red: 0.980, green: 0.220, blue: 0.243)        // #FA383E
    static let redSoft = Color(red: 1.0, green: 0.918, blue: 0.922)
    static let amber = Color(red: 0.851, green: 0.525, blue: 0.024)
    static let textPrimary = Color(red: 0.110, green: 0.118, blue: 0.129)// #1C1E21
    static let textSecondary = Color(red: 0.396, green: 0.404, blue: 0.420)// #65676B
    static let terminalBg = Color(red: 0.094, green: 0.098, blue: 0.102) // #18191A
    static let terminalGreen = Color(red: 0.329, green: 0.898, blue: 0.545)
    static let terminalBlue = Color(red: 0.431, green: 0.718, blue: 1.0)
    static let terminalRed = Color(red: 1.0, green: 0.451, blue: 0.467)
    static let terminalText = Color(red: 0.910, green: 0.918, blue: 0.933)
}

struct ContentView: View {
    @StateObject private var store = BoxStore()
    @StateObject private var scanner = NetworkScanner()
    @StateObject private var adb = ADBService()

    @State private var selectedTab: DockTab = .connect
    @State private var logFilter: LogFilter = .all
    @State private var commandText = "getprop ro.product.model"
    @State private var manualHost = ""
    @State private var manualPort = "5555"
    @State private var manualName = ""
    @State private var renamingBox: AndroidBox?
    @State private var renameText = ""
    @State private var showCopiedAlert = false

    private var isConnected: Bool { adb.connectedBox != nil }

    private var parsedPort: UInt16 {
        UInt16(manualPort.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 5555
    }

    private var targetBoxForShortcut: AndroidBox? {
        if let connected = adb.connectedBox { return connected }
        let host = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if NetworkScanner.isValidIPv4(host) {
            return AndroidBox(
                nickname: manualName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Box \(host)" : manualName.trimmingCharacters(in: .whitespacesAndNewlines),
                host: host,
                port: parsedPort
            )
        }
        return store.boxes.first
    }

    private var filteredLogs: [ADBLogEntry] {
        switch logFilter {
        case .all:
            return adb.logs
        case .commands:
            return adb.logs.filter { $0.level == .command }
        case .outputs:
            return adb.logs.filter { $0.level == .output }
        case .errors:
            return adb.logs.filter { $0.level == .error || $0.level == .warning }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            FBTheme.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar

                ScrollView {
                    LazyVStack(spacing: 12) {
                        switch selectedTab {
                        case .connect:
                            connectTabContent
                        case .command:
                            commandTabContent
                        case .logs:
                            logsTabContent
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 96)
                }
            }

            bottomDock
        }
        .preferredColorScheme(.light)
        .onAppear {
            if manualHost.isEmpty {
                manualHost = scanner.defaultManualIPPrefix
            }
            if adb.logs.isEmpty {
                if let localIP = scanner.detectedLocalIP {
                    adb.log(.info, "Sẵn sàng. IP iPhone: \(localIP) (dải \(scanner.subnetPrefix).x).")
                } else {
                    adb.log(.info, "Sẵn sàng. Dải mặc định: \(scanner.subnetPrefix).x.")
                }
            }
        }
        .alert("Đổi tên thiết bị", isPresented: Binding(
            get: { renamingBox != nil },
            set: { if !$0 { renamingBox = nil } }
        )) {
            TextField("Tên gợi nhớ", text: $renameText)
            Button("Hủy", role: .cancel) { renamingBox = nil }
            Button("Lưu") {
                if let box = renamingBox {
                    store.rename(box, to: renameText)
                }
                renamingBox = nil
            }
        }
        .alert("Đã sao chép LogADB", isPresented: $showCopiedAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(FBTheme.blue)
                    .frame(width: 36, height: 36)
                Image(systemName: "tv.and.mediabox.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("ADB BOX")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(FBTheme.blue)
                HStack(spacing: 5) {
                    Circle()
                        .fill(isConnected ? FBTheme.green : FBTheme.textSecondary.opacity(0.45))
                        .frame(width: 7, height: 7)
                    Text(adb.statusText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(FBTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            if isConnected {
                Button {
                    Task { await adb.disconnect() }
                } label: {
                    Text("Ngắt")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(FBTheme.redSoft)
                        .clipShape(Capsule())
                }
            } else if let ip = scanner.detectedLocalIP {
                Text(ip)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(FBTheme.blue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(FBTheme.blueSoft)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(FBTheme.card)
        .overlay(alignment: .bottom) {
            Rectangle().fill(FBTheme.border).frame(height: 1)
        }
    }

    // MARK: - Bottom Dock

    private var bottomDock: some View {
        HStack(spacing: 6) {
            ForEach(DockTab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 15, weight: active ? .bold : .medium))
                        Text(tab.rawValue)
                            .font(.system(size: 13, weight: active ? .bold : .semibold))
                    }
                    .foregroundColor(active ? FBTheme.blue : FBTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(active ? FBTheme.blueSoft : Color.clear)
                    .clipShape(Capsule())
                }
            }
        }
        .padding(6)
        .background(FBTheme.card)
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(FBTheme.border, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
    }

    // MARK: - Tab 1: Kết nối

    @ViewBuilder
    private var connectTabContent: some View {
        quickShortcutRow
        lanScannerCard
        manualIPCard
        if !scanner.results.isEmpty {
            scanResultsCard
        }
        if !store.boxes.isEmpty {
            savedBoxesCard
        }
    }

    private var quickShortcutRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Phím tắt nhanh")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Text(isConnected ? "Đã kết nối \(adb.connectedBox?.address ?? "") · Bỏ qua B1" : "Tự kết nối B1 rồi chạy B2")
                    .font(.system(size: 11))
                    .foregroundColor(FBTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            muteYouTubePillButton
        }
        .fbCardStyle()
    }

    private var muteYouTubePillButton: some View {
        Button {
            Task {
                await adb.runMuteYouTubeReading(targetBox: targetBoxForShortcut)
                selectedTab = .logs
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "speaker.slash.fill")
                    .font(.system(size: 11, weight: .bold))
                Text(adb.isExecuting ? "Đang chạy…" : "Tắt YT đọc")
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(FBTheme.blue)
            .clipShape(Capsule())
        }
        .disabled(adb.isExecuting || adb.isConnecting)
        .opacity((adb.isExecuting || adb.isConnecting) ? 0.65 : 1)
    }

    private var lanScannerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Quét mạng LAN", systemImage: "wifi")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Button {
                    scanner.refreshLocalNetwork()
                    manualHost = scanner.defaultManualIPPrefix
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(FBTheme.blue)
                        .padding(6)
                        .background(FBTheme.blueSoft)
                        .clipShape(Circle())
                }
            }

            HStack(spacing: 8) {
                TextField("Dải mạng (vd: 192.168.0)", text: $scanner.subnetPrefix)
                    .font(.system(size: 14, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .keyboardType(.decimalPad)

                TextField("Cổng", text: $manualPort)
                    .font(.system(size: 14, design: .monospaced))
                    .frame(width: 72)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .keyboardType(.numberPad)
            }

            if scanner.isScanning {
                ProgressView(value: scanner.progress)
                    .tint(FBTheme.blue)
            }

            Text(scanner.message)
                .font(.system(size: 12))
                .foregroundColor(FBTheme.textSecondary)

            HStack(spacing: 8) {
                Button {
                    let port = parsedPort
                    adb.log(.info, "Quét LAN \(scanner.subnetPrefix).1–254 cổng \(port)")
                    scanner.scan(port: port)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                        Text(scanner.isScanning ? "Đang quét…" : "Quét thiết bị")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(FBTheme.blue)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(scanner.isScanning)

                if scanner.isScanning {
                    Button {
                        scanner.stop()
                    } label: {
                        Text("Dừng")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(FBTheme.red)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(FBTheme.redSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
        .fbCardStyle()
    }

    private var manualIPCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Nhập IP thủ công", systemImage: "keyboard")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            TextField("Địa chỉ IP (vd: \(scanner.defaultManualIPPrefix)226)", text: $manualHost)
                .font(.system(size: 14, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .keyboardType(.decimalPad)
                .autocorrectionDisabled()

            HStack(spacing: 8) {
                TextField("Tên gợi nhớ (tuỳ chọn)", text: $manualName)
                    .font(.system(size: 14))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Button {
                    let host = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard NetworkScanner.isValidIPv4(host) else {
                        adb.log(.error, "IP không hợp lệ: \(host)")
                        return
                    }
                    let name = manualName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let box = AndroidBox(nickname: name.isEmpty ? "Box \(host)" : name, host: host, port: parsedPort)
                    store.upsert(box)
                    Task {
                        let ok = await adb.connect(to: box)
                        if ok { selectedTab = .command }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if adb.isConnecting {
                            ProgressView()
                                .tint(.white)
                                .scaleEffect(0.8)
                        }
                        Text(adb.isConnecting ? "Đang nối" : "Kết nối")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(FBTheme.green)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(adb.isConnecting)
            }
        }
        .fbCardStyle()
    }

    private var scanResultsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Thiết bị tìm thấy (\(scanner.results.count))")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            ForEach(scanner.results) { item in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(item.host):\(item.port)")
                            .font(.system(size: 14, weight: .semibold, design: .monospaced))
                            .foregroundColor(FBTheme.textPrimary)
                        Text("Mở cổng ADB TCP")
                            .font(.system(size: 11))
                            .foregroundColor(FBTheme.green)
                    }
                    Spacer()
                    Button("Kết nối") {
                        manualHost = item.host
                        manualPort = String(item.port)
                        let box = AndroidBox(nickname: "Box \(item.host)", host: item.host, port: item.port)
                        store.upsert(box)
                        Task {
                            let ok = await adb.connect(to: box)
                            if ok { selectedTab = .command }
                        }
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(FBTheme.blue)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(FBTheme.blueSoft)
                    .clipShape(Capsule())
                }
                .padding(.vertical, 4)
            }
        }
        .fbCardStyle()
    }

    private var savedBoxesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Thiết bị đã lưu")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            ForEach(store.boxes) { box in
                let isActive = adb.connectedBox?.address == box.address
                HStack(spacing: 10) {
                    Circle()
                        .fill(isActive ? FBTheme.green : FBTheme.border)
                        .frame(width: 9, height: 9)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(box.nickname)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(FBTheme.textPrimary)
                        Text(box.address)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(FBTheme.textSecondary)
                    }

                    Spacer()

                    Button {
                        renamingBox = box
                        renameText = box.nickname
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 13))
                            .foregroundColor(FBTheme.textSecondary)
                            .padding(6)
                    }

                    Button {
                        store.remove(box)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13))
                            .foregroundColor(FBTheme.red)
                            .padding(6)
                    }

                    Button(isActive ? "Đang nối" : "Kết nối") {
                        Task {
                            let ok = await adb.connect(to: box)
                            if ok { selectedTab = .command }
                        }
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(isActive ? FBTheme.green : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(isActive ? FBTheme.greenSoft : FBTheme.blue)
                    .clipShape(Capsule())
                }
                .padding(.vertical, 4)
            }
        }
        .fbCardStyle()
    }

    // MARK: - Tab 2: Lệnh

    @ViewBuilder
    private var commandTabContent: some View {
        terminalCard
        liveOutputCard
        if !adb.commandHistory.isEmpty {
            commandHistoryCard
        }
    }

    private var terminalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Gửi lệnh ADB Shell", systemImage: "terminal")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                muteYouTubePillButton
            }

            if !isConnected {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12))
                    Text("Hãy kết nối ADB ở mục Kết nối trước khi nhập lệnh.")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(FBTheme.amber)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            TextField("Nhập lệnh (vd: getprop ro.product.model)", text: $commandText)
                .font(.system(size: 13, design: .monospaced))
                .padding(10)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .disabled(!isConnected || adb.isExecuting)

            HStack(spacing: 8) {
                Button {
                    let cmd = commandText
                    Task { await adb.execute(cmd) }
                } label: {
                    HStack(spacing: 6) {
                        if adb.isExecuting {
                            ProgressView().tint(.white).scaleEffect(0.8)
                        } else {
                            Image(systemName: "paperplane.fill")
                        }
                        Text(adb.isExecuting ? "Đang chạy…" : "Gửi lệnh")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(isConnected ? FBTheme.blue : FBTheme.textSecondary.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(!isConnected || adb.isExecuting)

                Button("Model") { commandText = "getprop ro.product.model" }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.blue)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .disabled(!isConnected)

                Button("Android") { commandText = "getprop ro.build.version.release" }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.blue)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .disabled(!isConnected)
            }
        }
        .fbCardStyle()
    }

    private var liveOutputCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Phản hồi (CMD)", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                if !adb.liveBoxOutput.isEmpty {
                    Button {
                        UIPasteboard.general.string = adb.liveBoxOutput
                        showCopiedAlert = true
                    } label: {
                        Text("Copy")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(FBTheme.blue)
                    }
                }
            }

            Text(adb.liveBoxOutput.isEmpty ? "C:\\> Chưa có phản hồi từ Box." : adb.liveBoxOutput)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(FBTheme.terminalGreen)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(FBTheme.terminalBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .textSelection(.enabled)
        }
        .fbCardStyle()
    }

    private var commandHistoryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lịch sử lệnh (\(adb.commandHistory.count))")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            ForEach(adb.commandHistory.prefix(25)) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(item.statusLabel)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(item.succeeded ? FBTheme.green : FBTheme.red)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(item.succeeded ? FBTheme.greenSoft : FBTheme.redSoft)
                            .clipShape(Capsule())
                        Spacer()
                        Text("\(item.durationMs) ms")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(FBTheme.textSecondary)
                    }
                    Text("C:\\> adb shell \(item.command)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(FBTheme.textPrimary)
                        .lineLimit(2)
                    Text(item.output)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(FBTheme.textSecondary)
                        .lineLimit(6)
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .fbCardStyle()
    }

    // MARK: - Tab 3: LogADB

    @ViewBuilder
    private var logsTabContent: some View {
        liveOutputCard

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("LogADB (\(filteredLogs.count))", systemImage: "text.alignleft")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Button {
                    UIPasteboard.general.string = adb.exportLogsText()
                    showCopiedAlert = true
                } label: {
                    Text("Sao chép")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(FBTheme.blueSoft)
                        .clipShape(Capsule())
                }
                Button {
                    adb.clearLogs()
                } label: {
                    Text("Xóa")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.red)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(FBTheme.redSoft)
                        .clipShape(Capsule())
                }
            }

            HStack(spacing: 6) {
                ForEach(LogFilter.allCases) { filter in
                    let active = logFilter == filter
                    Button {
                        logFilter = filter
                    } label: {
                        Text(filter.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(active ? .white : FBTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(active ? FBTheme.blue : FBTheme.inputBg)
                            .clipShape(Capsule())
                    }
                }
            }

            LazyVStack(alignment: .leading, spacing: 6) {
                ForEach(filteredLogs) { entry in
                    Text(entry.formattedLine)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(logColor(for: entry.level))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FBTheme.terminalBg)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .fbCardStyle()
    }

    private func logColor(for level: ADBLogLevel) -> Color {
        switch level {
        case .command: return FBTheme.terminalBlue
        case .output: return FBTheme.terminalGreen
        case .error: return FBTheme.terminalRed
        case .warning: return Color.yellow
        case .info: return FBTheme.terminalText
        }
    }
}

private extension View {
    func fbCardStyle() -> some View {
        self
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FBTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(FBTheme.border, lineWidth: 1)
            )
    }
}
