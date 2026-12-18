import SwiftUI
import UIKit

private enum DockTab: String, CaseIterable, Identifiable {
    case connect = "Kết nối"
    case terminal = "Lệnh"
    case logs = "LogADB"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .connect: return "dot.radiowaves.left.and.right"
        case .terminal: return "terminal.fill"
        case .logs: return "doc.text.magnifyingglass"
        }
    }
}

private enum LogFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case commands = "Lệnh"
    case responses = "Phản hồi"
    case errors = "Lỗi"
    var id: String { rawValue }
}

private struct GlassCard<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.45), .white.opacity(0.12), .cyan.opacity(0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.22), radius: 16, x: 0, y: 10)
    }
}

struct ContentView: View {
    @StateObject private var store = BoxStore()
    @StateObject private var scanner = NetworkScanner()
    @StateObject private var adb = ADBService()
    @State private var activeTab: DockTab = .connect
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
    @Namespace private var dockNS

    private let quickCommands = [
        "getprop ro.product.model",
        "pm list packages -3",
        "ip addr show wlan0",
        "dumpsys battery"
    ]

    private var isConnected: Bool { adb.connectedBox != nil }

    var body: some View {
        ZStack {
            ambientBackground

            VStack(spacing: 0) {
                topBar
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        switch activeTab {
                        case .connect:
                            statusBanner
                            if isConnected { youtubeStatusCard }
                            scanCard
                            manualIPCard
                            savedBoxesCard
                        case .terminal:
                            youtubeStatusCard
                            terminalCard
                            commandHistoryCard
                        case .logs:
                            liveOutputCard
                            adbLogCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 108)
                }
            }

            VStack {
                Spacer()
                if let copiedToast {
                    Text(copiedToast)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.35), lineWidth: 1))
                        .padding(.bottom, 8)
                        .transition(.opacity.combined(with: .scale))
                }
                floatingDock
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }
        }
        .preferredColorScheme(.dark)
        .tint(.cyan)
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
                let netNote = scanner.detectedLocalIP.map { "IP iPhone: \($0) (dải \(scanner.subnetPrefix).x)" } ?? "Dùng dải mặc định \(scanner.subnetPrefix).x"
                adb.log(.info, "Ứng dụng sẵn sàng. \(netNote).")
            }
        }
        .onChange(of: scanner.subnetPrefix) { _ in prefillManualIPIfNeeded() }
    }

    private var ambientBackground: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.04, green: 0.08, blue: 0.16), Color(red: 0.03, green: 0.14, blue: 0.24), Color(red: 0.05, green: 0.07, blue: 0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.cyan.opacity(0.30))
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: 130, y: -280)
            Circle()
                .fill(Color.blue.opacity(0.32))
                .frame(width: 300, height: 300)
                .blur(radius: 100)
                .offset(x: -140, y: 120)
            Circle()
                .fill(Color.indigo.opacity(0.26))
                .frame(width: 240, height: 240)
                .blur(radius: 85)
                .offset(x: 120, y: 340)
        }
        .ignoresSafeArea()
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ADB BOX")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                Text(isConnected ? (adb.connectedBox?.address ?? "Đã kết nối") : "Chưa kết nối Android Box")
                    .font(.caption.monospaced())
                    .foregroundStyle(isConnected ? .green : .white.opacity(0.7))
            }
            Spacer()
            Button {
                prefillManualIPIfNeeded()
                showAdd = true
            } label: {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var floatingDock: some View {
        HStack(spacing: 6) {
            ForEach(DockTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        activeTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.icon)
                            .font(.subheadline.weight(.semibold))
                        if isSelected {
                            Text(tab.rawValue)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(isSelected ? .white : .white.opacity(0.68))
                    .padding(.horizontal, isSelected ? 18 : 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: isSelected ? .infinity : nil)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.cyan.opacity(0.55), Color.blue.opacity(0.55)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(Capsule().stroke(.white.opacity(0.45), lineWidth: 1))
                                .matchedGeometryEffect(id: "dockPill", in: dockNS)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule().stroke(
                LinearGradient(
                    colors: [.white.opacity(0.45), .white.opacity(0.14), .cyan.opacity(0.25)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        )
        .shadow(color: .black.opacity(0.35), radius: 20, x: 0, y: 10)
    }

    private var statusBanner: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(isConnected ? Color.green : Color.orange)
                        .frame(width: 10, height: 10)
                        .shadow(color: isConnected ? .green : .orange, radius: 6)
                    Text(adb.statusText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    if isConnected {
                        Button("Ngắt") { Task { await adb.disconnect() } }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.red.opacity(0.18), in: Capsule())
                    }
                }
                if let error = adb.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red.opacity(0.95))
                }
            }
        }
    }

    private var youtubeStatusCard: some View {
        GlassCard {
            HStack(spacing: 10) {
                Image(systemName: youtubeIcon)
                    .font(.headline)
                    .foregroundStyle(youtubeColor)
                    .frame(width: 34, height: 34)
                    .background(youtubeColor.opacity(0.18), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(youtubeTitle)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                    Text(youtubeSubtitle)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(2)
                }
                Spacer(minLength: 4)

                // Phím tắt gọn nhẹ (bé lại theo yêu cầu)
                Button {
                    triggerMuteYouTubeReading()
                } label: {
                    if adb.isExecuting || adb.isConnecting {
                        ProgressView().scaleEffect(0.75).tint(.white)
                    } else {
                        Text("Tắt YT đọc")
                            .font(.caption2.weight(.bold))
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(youtubeColor.opacity(0.32), in: Capsule())
                .overlay(Capsule().stroke(youtubeColor.opacity(0.65), lineWidth: 1))
                .foregroundStyle(.white)
                .disabled(adb.isExecuting || adb.isConnecting)

                if isConnected {
                    Button {
                        Task { await adb.checkYouTubeReadingStatus() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(.white.opacity(0.12), in: Circle())
                    }
                    .disabled(adb.isExecuting || adb.isConnecting)
                }
            }
        }
    }

    private var youtubeIcon: String {
        switch adb.youtubeMuteStatus {
        case .muted: return "checkmark.shield.fill"
        case .active: return "speaker.wave.2.fill"
        case .checking: return "hourglass"
        case .failed: return "exclamationmark.circle.fill"
        case .unknown: return "speaker.slash.fill"
        }
    }

    private var youtubeColor: Color {
        switch adb.youtubeMuteStatus {
        case .muted: return .green
        case .active: return .orange
        case .checking: return .cyan
        case .failed: return .red
        case .unknown: return .orange
        }
    }

    private var youtubeTitle: String {
        switch adb.youtubeMuteStatus {
        case .muted: return "Đã tắt tiếng YouTube đọc"
        case .active: return "Chưa tắt tiếng YouTube đọc"
        case .checking: return "Đang kiểm tra trên Box…"
        case .failed: return "Không kiểm tra được"
        case .unknown: return "Phím tắt YouTube đọc"
        }
    }

    private var youtubeSubtitle: String {
        switch adb.youtubeMuteStatus {
        case .muted(let detail): return detail
        case .active(let detail): return "Gợi ý bấm 'Tắt YT đọc' (\(detail))"
        case .checking: return "Đang đọc cài đặt trợ năng từ Android Box"
        case .failed(let detail): return detail
        case .unknown: return isConnected ? "Bỏ qua B1 · chạy B2 tắt trợ năng" : "Chưa kết nối · chạy B1 rồi B2"
        }
    }

    private var scanCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    cardHeader(
                        "Quét mạng LAN",
                        subtitle: scanner.detectedLocalIP.map { "IP iPhone: \($0)" } ?? "Dải mạng modem hiện tại"
                    )
                    Spacer()
                    Button {
                        scanner.refreshLocalNetwork()
                        manualHost = scanner.defaultManualIPPrefix
                        adb.log(.info, "Làm mới dải mạng theo modem: \(scanner.subnetPrefix).x")
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption.weight(.bold))
                            .frame(width: 30, height: 30)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "wifi.router").foregroundStyle(.cyan)
                    TextField("192.168.1", text: $scanner.subnetPrefix)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.numbersAndPunctuation)
                    Text(".1–254 :").font(.caption).foregroundStyle(.white.opacity(0.6))
                    TextField("5555", text: $scanPort)
                        .font(.subheadline.monospaced())
                        .keyboardType(.numberPad)
                        .frame(width: 54)
                        .multilineTextAlignment(.trailing)
                }
                .padding(11)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                if scanner.isScanning {
                    Button(role: .destructive) {
                        scanner.stop()
                        adb.log(.warning, "Đã dừng quét LAN.")
                    } label: {
                        Label("Dừng quét", systemImage: "stop.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .background(Color.red.opacity(0.25), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    Button {
                        let port = UInt16(scanPort) ?? 5555
                        adb.log(.info, "Quét LAN \(scanner.subnetPrefix).1–254 cổng \(port)")
                        scanner.scan(port: port)
                    } label: {
                        Label("Quét tìm Android Box", systemImage: "dot.radiowaves.left.and.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .background(LinearGradient(colors: [.cyan.opacity(0.65), .blue.opacity(0.65)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                if scanner.isScanning || scanner.progress > 0 {
                    ProgressView(value: scanner.progress).tint(.cyan)
                }
                Text(scanner.message)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.75))

                if !scanner.results.isEmpty {
                    Divider().overlay(.white.opacity(0.15))
                    ForEach(scanner.results) { result in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.host).font(.subheadline.monospaced().weight(.semibold)).foregroundStyle(.white)
                                Text("TCP \(result.port) đang mở").font(.caption2).foregroundStyle(.white.opacity(0.65))
                            }
                            Spacer()
                            Button("Kết nối") { addAndConnect(host: result.host, port: result.port) }
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.cyan.opacity(0.35), in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                }
            }
        }
    }

    private var manualIPCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 11) {
                cardHeader(
                    "Nhập IP thủ công",
                    subtitle: scanner.didFinishScan && scanner.results.isEmpty
                        ? "Không quét thấy Box — nhập IP theo dải modem"
                        : "Mặc định điền theo modem (\(scanner.defaultManualIPPrefix)x)"
                )
                HStack(spacing: 8) {
                    TextField("\(scanner.defaultManualIPPrefix)100", text: $manualHost)
                        .font(.subheadline.monospaced())
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(11)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Text(":").font(.body.monospaced().weight(.bold)).foregroundStyle(.white.opacity(0.6))
                    TextField("5555", text: $manualPort)
                        .font(.subheadline.monospaced())
                        .keyboardType(.numberPad)
                        .frame(width: 66)
                        .multilineTextAlignment(.center)
                        .padding(11)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                HStack(spacing: 8) {
                    TextField("Biệt danh (tùy chọn)", text: $manualNickname)
                        .font(.subheadline)
                        .padding(11)
                        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button { connectManualIP() } label: {
                        Text("Kết nối")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                    }
                    .background(Color.cyan.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .disabled(adb.isConnecting)
                }
                if let manualError {
                    Text(manualError).font(.caption).foregroundStyle(.red)
                }
            }
        }
    }

    private var savedBoxesCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                cardHeader("Box đã lưu", subtitle: "Chạm biểu tượng 3 chấm để kết nối / đổi tên / xóa")
                if store.boxes.isEmpty {
                    Text("Chưa có Box nào được lưu.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                } else {
                    ForEach(store.boxes) { box in
                        HStack(spacing: 12) {
                            Image(systemName: "tv.fill")
                                .foregroundStyle(adb.connectedBox?.id == box.id ? .green : .cyan)
                                .frame(width: 38, height: 38)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(box.nickname).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                Text(box.address).font(.caption.monospaced()).foregroundStyle(.white.opacity(0.65))
                            }
                            Spacer()
                            Menu {
                                Button { Task { await adb.connect(to: box) } } label: { Label("Kết nối", systemImage: "link") }
                                Button { editingBox = box; nicknameDraft = box.nickname; showRename = true } label: { Label("Đổi biệt danh", systemImage: "pencil") }
                                Button(role: .destructive) { store.remove(box) } label: { Label("Xóa", systemImage: "trash") }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(.title3)
                                    .foregroundStyle(.white.opacity(0.8))
                                    .padding(4)
                            }
                        }
                        .padding(10)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    private var terminalCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                cardHeader(
                    "Gửi lệnh ADB",
                    subtitle: isConnected ? "Tự kèm mã thoát (exit code) để xác nhận thành công" : "Kết nối Android Box trước khi nhập lệnh"
                )
                if !isConnected {
                    Label("Khung nhập lệnh đang khóa cho tới khi kết nối ADB.", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(quickCommands, id: \.self) { sample in
                            Button(sample) { command = sample }
                                .font(.caption2.monospaced())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.white.opacity(0.12), in: Capsule())
                                .foregroundStyle(.white.opacity(isConnected ? 0.95 : 0.45))
                                .disabled(!isConnected || adb.isExecuting)
                        }
                    }
                }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField(
                        isConnected ? "Ví dụ: getprop ro.product.model" : "Kết nối ADB để mở khóa",
                        text: $command,
                        axis: .vertical
                    )
                    .font(.system(.subheadline, design: .monospaced))
                    .lineLimit(2...5)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(11)
                    .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .disabled(!isConnected || adb.isExecuting)
                    .onSubmit { sendCommand() }

                    Button { sendCommand() } label: {
                        if adb.isExecuting {
                            ProgressView().tint(.white).frame(width: 44, height: 44)
                        } else {
                            Image(systemName: "paperplane.fill").foregroundStyle(.white).frame(width: 44, height: 44)
                        }
                    }
                    .background(Color.cyan.opacity(isConnected ? 0.55 : 0.2), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .disabled(!isConnected || adb.isExecuting || command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .opacity(isConnected ? 1 : 0.6)
            }
        }
    }

    private var commandHistoryCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    cardHeader("Kết quả lệnh", subtitle: "\(adb.commandHistory.count) lệnh đã gửi")
                    Spacer()
                    if !adb.commandHistory.isEmpty {
                        Button("Xóa") { adb.commandHistory.removeAll() }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                    }
                }
                if adb.commandHistory.isEmpty {
                    Text("Chưa có lệnh nào được gửi.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                } else {
                    ForEach(adb.commandHistory) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("$ \(entry.command)")
                                    .font(.caption.monospaced().weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(2)
                                Spacer()
                                Text(entry.statusLabel)
                                    .font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background((entry.succeeded ? Color.green : Color.red).opacity(0.22), in: Capsule())
                                    .foregroundStyle(entry.succeeded ? .green : .red)
                            }
                            Text(entry.output)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.88))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .padding(.vertical, 4)
                        Divider().overlay(.white.opacity(0.12))
                    }
                }
            }
        }
    }

    private var liveOutputCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    cardHeader("Phản hồi trực tiếp từ Box", subtitle: adb.isExecuting ? "Đang nhận dữ liệu…" : "Hiển thị luồng stdout/stderr gần nhất")
                    Spacer()
                    if adb.isExecuting { ProgressView().tint(.cyan).scaleEffect(0.85) }
                }
                ScrollView {
                    Text(adb.liveBoxOutput.isEmpty ? "(Đang chờ phản hồi từ Android Box…)" : adb.liveBoxOutput)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(adb.liveBoxOutput.isEmpty ? .white.opacity(0.5) : .green.opacity(0.95))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 72, maxHeight: 140)
                .padding(10)
                .background(.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var adbLogCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    cardHeader("LogADB", subtitle: "Tất cả lệnh, phản hồi Box và mã lỗi")
                    Spacer()
                    Button {
                        UIPasteboard.general.string = adb.exportLogsText()
                        showToast("Đã sao chép LogADB")
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption.weight(.bold))
                            .frame(width: 30, height: 30)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    .disabled(adb.logs.isEmpty)
                    Button(role: .destructive) { adb.clearLogs() } label: {
                        Image(systemName: "trash")
                            .font(.caption.weight(.bold))
                            .frame(width: 30, height: 30)
                            .background(Color.red.opacity(0.20), in: Circle())
                    }
                }

                Picker("Lọc log", selection: $logFilter) {
                    ForEach(LogFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                let items = filteredLogs
                if items.isEmpty {
                    Text("Chưa có log phù hợp.")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                } else {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(items) { entry in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(entry.formattedTime)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.55))
                                    Text(entry.level.rawValue)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(color(for: entry.level).opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                                        .foregroundStyle(color(for: entry.level))
                                    if let cmd = entry.command, !cmd.isEmpty {
                                        Text("$ \(cmd)")
                                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                    }
                                }
                                Text(entry.message)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(entry.level == .error ? .red.opacity(0.95) : .white.opacity(0.88))
                                    .textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Divider().overlay(.white.opacity(0.12))
                        }
                    }
                }
            }
        }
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
                    Section { Text(manualError).font(.footnote).foregroundStyle(.red) }
                }
                Section {
                    Text("IP mặc định theo dải modem (\(scanner.defaultManualIPPrefix)x). Cổng mặc định 5555.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Thêm Android Box")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hủy") { showAdd = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu & kết nối") {
                        if connectManualIP() { showAdd = false }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var filteredLogs: [ADBLogEntry] {
        switch logFilter {
        case .all: return adb.logs
        case .commands: return adb.logs.filter { $0.level == .command }
        case .responses: return adb.logs.filter { $0.level == .output }
        case .errors: return adb.logs.filter { $0.level == .error || $0.level == .warning }
        }
    }

    private func color(for level: ADBLogLevel) -> Color {
        switch level {
        case .info: return .cyan
        case .command: return .purple
        case .output: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }

    private func cardHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline).foregroundStyle(.white)
            Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.68))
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
        Task {
            await adb.runMuteYouTubeReading(targetBox: target)
        }
    }

    @discardableResult
    private func connectManualIP() -> Bool {
        let cleanHost = manualHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard NetworkScanner.isValidIPv4(cleanHost) else {
            let msg = "IP không hợp lệ. Ví dụ: \(scanner.defaultManualIPPrefix)100"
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
