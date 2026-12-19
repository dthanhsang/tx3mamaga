import SwiftUI
import UIKit
import MapKit
import UniformTypeIdentifiers

private enum DockTab: String, CaseIterable, Identifiable {
    case connect = "Kết nối"
    case command = "Lệnh"
    case utilities = "Tiện ích"
    case install = "Lắp đặt"
    case backup = "Sao lưu"
    case about = "Giới thiệu"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .connect: return "wifi"
        case .command: return "terminal.fill"
        case .utilities: return "square.grid.2x2.fill"
        case .install: return "wrench.and.screwdriver.fill"
        case .backup: return "externaldrive.fill"
        case .about: return "info.circle.fill"
        }
    }
}

private enum CommandSubTab: String, CaseIterable, Identifiable {
    case shell = "Gửi lệnh"
    case tools = "Công cụ"
    case apps = "Ứng dụng"
    case logs = "LogADB"

    var id: String { rawValue }
}

private enum AppListCategory: String, CaseIterable, Identifiable {
    case user = "Cài đặt"
    case system = "Hệ thống"

    var id: String { rawValue }
}

private enum ToastStyle {
    case success
    case error
    case warning
    case info

    var color: Color {
        switch self {
        case .success: return FBTheme.green
        case .error: return FBTheme.red
        case .warning: return FBTheme.amber
        case .info: return FBTheme.blue
        }
    }

    var icon: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .error: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        }
    }
}

private struct ToastBanner: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let style: ToastStyle
}

private enum PowerAction: String, Identifiable {
    case reboot = "Khởi động lại Box"
    case recovery = "Vào chế độ Recovery"
    case screenPower = "Tắt / Bật màn hình"

    var id: String { rawValue }
    var detail: String {
        switch self {
        case .reboot: return "Lệnh: adb shell reboot"
        case .recovery: return "Lệnh: adb shell reboot recovery"
        case .screenPower: return "Lệnh: adb shell input keyevent 26"
        }
    }
}

private enum InstallSubTab: String, CaseIterable, Identifiable {
    case form = "Nhập mới"
    case list = "Danh sách"
    case team = "Nhóm"

    var id: String { rawValue }
}

private enum InstallEditMode: String, Identifiable {
    case replaceFaulty = "Thay thế box lỗi (đổi MAC)"
    case switchService = "Chuyển đổi dịch vụ"
    case retrieve = "Thu hồi box"
    case editInfo = "Chỉnh sửa thông tin"

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .replaceFaulty: return "Thay thế box lỗi"
        case .switchService: return "Chuyển đổi dịch vụ"
        case .retrieve: return "Thu hồi box"
        case .editInfo: return "Chỉnh sửa thông tin"
        }
    }
}

private enum InstallListBucket: String, CaseIterable, Identifiable {
    case international = "Quốc tế"
    case japanese = "Nhật"
    case newhome = "Newhome"
    case sakura = "Sakura"
    case retrieved = "Đã thu hồi"

    var id: String { rawValue }

    var serviceType: BoxServiceType? {
        switch self {
        case .international: return .international
        case .japanese: return .japanese
        case .newhome: return .newhome
        case .sakura: return .sakura
        case .retrieved: return nil
        }
    }

    var accentColor: Color {
        switch self {
        case .international, .japanese, .newhome, .sakura: return FBTheme.blue
        case .retrieved: return FBTheme.red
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

private enum BoxFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case pending = "Chưa làm"
    case done = "Đã làm"

    var id: String { rawValue }
}

private enum BackupSubTab: String, CaseIterable, Identifiable {
    case report = "Báo cáo & Sao lưu"
    case map = "Bản đồ"

    var id: String { rawValue }
}

private enum FBTheme {
    private static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    static let canvas = adaptive(
        light: UIColor(red: 0.914, green: 0.949, blue: 0.988, alpha: 1),
        dark: UIColor(red: 0.035, green: 0.055, blue: 0.098, alpha: 1)
    )
    static let canvasAccent = adaptive(
        light: UIColor(red: 0.847, green: 0.910, blue: 0.988, alpha: 1),
        dark: UIColor(red: 0.067, green: 0.118, blue: 0.208, alpha: 1)
    )
    static let card = adaptive(
        light: UIColor(white: 1.0, alpha: 0.82),
        dark: UIColor(red: 0.090, green: 0.125, blue: 0.196, alpha: 0.78)
    )
    static let border = adaptive(
        light: UIColor(white: 1.0, alpha: 0.88),
        dark: UIColor(red: 0.50, green: 0.68, blue: 0.95, alpha: 0.22)
    )
    static let inputBg = adaptive(
        light: UIColor(red: 0.918, green: 0.945, blue: 0.984, alpha: 0.85),
        dark: UIColor(red: 0.145, green: 0.192, blue: 0.286, alpha: 0.72)
    )
    static let blue = Color(red: 0.094, green: 0.467, blue: 0.949)       // #1877F2
    static let blueSoft = adaptive(
        light: UIColor(red: 0.906, green: 0.953, blue: 1.0, alpha: 1),
        dark: UIColor(red: 0.102, green: 0.200, blue: 0.341, alpha: 1)
    )
    static let green = Color(red: 0.192, green: 0.635, blue: 0.298)      // #31A24C
    static let greenSoft = adaptive(
        light: UIColor(red: 0.902, green: 0.961, blue: 0.914, alpha: 1),
        dark: UIColor(red: 0.094, green: 0.243, blue: 0.133, alpha: 1)
    )
    static let red = Color(red: 0.980, green: 0.220, blue: 0.243)        // #FA383E
    static let redSoft = adaptive(
        light: UIColor(red: 1.0, green: 0.918, blue: 0.922, alpha: 1),
        dark: UIColor(red: 0.310, green: 0.118, blue: 0.125, alpha: 1)
    )
    static let amber = Color(red: 1.0, green: 0.584, blue: 0.0)          // #FF9500
    static let textPrimary = adaptive(
        light: UIColor(red: 0.110, green: 0.118, blue: 0.129, alpha: 1),
        dark: UIColor(red: 0.894, green: 0.902, blue: 0.922, alpha: 1)
    )
    static let textSecondary = adaptive(
        light: UIColor(red: 0.396, green: 0.404, blue: 0.420, alpha: 1),
        dark: UIColor(red: 0.690, green: 0.702, blue: 0.722, alpha: 1)
    )
    static let terminalBg = Color(red: 0.094, green: 0.098, blue: 0.102) // #18191A
    static let terminalGreen = Color(red: 0.329, green: 0.898, blue: 0.545)
    static let terminalBlue = Color(red: 0.431, green: 0.718, blue: 1.0)
    static let terminalRed = Color(red: 1.0, green: 0.451, blue: 0.467)
    static let terminalText = Color(red: 0.910, green: 0.918, blue: 0.933)
}

private struct ShareFileItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct BoxMapPin: Identifiable {
    let id: UUID
    let coordinate: CLLocationCoordinate2D
    let title: String
    let color: Color
    let adbBox: AndroidBox?
    let installation: BoxInstallation?
}

struct ContentView: View {
    @StateObject private var store = BoxStore()
    @StateObject private var scanner = NetworkScanner()
    @StateObject private var adb = ADBService()
    @StateObject private var locationService = LocationService()
    @StateObject private var teamSync = FirebaseTeamSync()

    @AppStorage("adbbox.darkMode") private var isDarkMode = false
    @State private var showAPKImporter = false
    @State private var appSearchText = ""
    @State private var selectedTab: DockTab = .connect
    @State private var commandSubTab: CommandSubTab = .shell
    @State private var backupSubTab: BackupSubTab = .report
    @State private var logFilter: LogFilter = .all
    @State private var boxFilter: BoxFilter = .all
    @State private var exportRange: ExportDateRange = .all
    @State private var exportCustomStart: Date = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var exportCustomEnd: Date = .now
    @State private var installExportRange: ExportDateRange = .all
    @State private var installCustomStart: Date = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var installCustomEnd: Date = .now
    @State private var didManuallyEditInstallAddress = false
    @State private var installActionType: InstallationActionType = .newInstall
    @State private var installOldMAC = ""
    @State private var installPreviousService: BoxServiceType = .international
    @State private var pendingPowerAction: PowerAction?
    @State private var pendingDuplicateInstall: BoxInstallation?
    @State private var selectedInstallForAction: BoxInstallation?
    @State private var editingInstallTarget: BoxInstallation?
    @State private var editingInstallMode: InstallEditMode?
    @State private var editNewMAC = ""
    @State private var editService: BoxServiceType = .international
    @State private var editAddress = ""
    @State private var editRoom = ""
    @State private var editEmail = ""
    @State private var editNote = ""
    @State private var editBanner: ToastBanner?
    @State private var editBannerTask: Task<Void, Never>?
    @State private var editIsScanningMAC = false
    @State private var editIsFetchingADB = false
    @State private var showEditCameraPicker = false
    @State private var showEditPhotoPicker = false
    @State private var editAlertTitle = ""
    @State private var editAlertMessage = ""
    @State private var showEditAlert = false
    @State private var installListBucket: InstallListBucket = .international
    @State private var showInstallHistorySheet = false
    @State private var teamNameInput = ""
    @State private var teamCodeInput = ""
    @State private var isKeyboardVisible = false
    @State private var searchText = ""

    @State private var commandText = "getprop ro.product.model"
    @State private var appListCategory: AppListCategory = .user
    @State private var toastItem: ToastBanner?
    @State private var toastTask: Task<Void, Never>?
    @State private var pendingClearPkg: String?
    @State private var pendingUninstallPkg: String?
    @State private var pendingLauncher: LauncherOption?
    @State private var disableDefaultLaunchersOnSwitch = true
    @State private var grantTVOSOptionalPermissions = true
    @State private var showTVOSLocalAPKImporter = false
    @State private var showConfirmInstallTVOS = false
    @State private var showConfirmRestoreTVOS = false

    // State cho mục Lắp đặt Box
    @State private var installAddress = ""
    @State private var installRoom = ""
    @State private var installMAC = ""
    @State private var installService: BoxServiceType = .international
    @State private var installEmail = ""
    @State private var installNote = ""
    @State private var installLat: Double?
    @State private var installLon: Double?
    @State private var isScanningMAC = false
    @State private var showCameraPicker = false
    @State private var showPhotoPicker = false
    @State private var installSubTab: InstallSubTab = .form
    @State private var installSearch = ""
    @State private var showADBMapPins = true
    @State private var showInstallMapPins = true
    @State private var selectedPinInstall: BoxInstallation?
    @State private var showAddMacro = false
    @State private var newMacroTitle = ""
    @State private var newMacroCommand = ""

    @State private var manualHost = ""
    @State private var manualPort = "5555"
    @State private var manualName = ""

    @State private var renamingBox: AndroidBox?
    @State private var renameText = ""
    @State private var notingBox: AndroidBox?
    @State private var noteText = ""

    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showAlert = false
    @State private var shareItem: ShareFileItem?
    @State private var showImporter = false
    @State private var pendingRestoreData: Data?
    @State private var showRestoreChoice = false

    @State private var mapRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 21.0285, longitude: 105.8542),
        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
    )
    @State private var selectedPinBox: AndroidBox?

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
                port: parsedPort,
                latitude: locationService.lastLatitude,
                longitude: locationService.lastLongitude,
                locationName: locationService.lastAddress
            )
        }
        return store.boxes.first
    }

    private var filteredBoxes: [AndroidBox] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.boxes.filter { box in
            switch boxFilter {
            case .all: break
            case .pending: if box.isCompleted { return false }
            case .done: if !box.isCompleted { return false }
            }
            if query.isEmpty { return true }
            return box.displayTitle.lowercased().contains(query)
                || box.nickname.lowercased().contains(query)
                || box.host.lowercased().contains(query)
                || (box.macAddress?.lowercased().contains(query) ?? false)
                || (box.locationName?.lowercased().contains(query) ?? false)
                || (box.note?.lowercased().contains(query) ?? false)
        }
    }

    private var filteredLogs: [ADBLogEntry] {
        switch logFilter {
        case .all: return adb.logs
        case .commands: return adb.logs.filter { $0.level == .command }
        case .outputs: return adb.logs.filter { $0.level == .output }
        case .errors: return adb.logs.filter { $0.level == .error || $0.level == .warning }
        }
    }

    private var mapPins: [BoxMapPin] {
        var pins: [BoxMapPin] = []
        if showADBMapPins {
            pins.append(contentsOf: store.boxes.compactMap { box in
                guard let lat = box.latitude, let lon = box.longitude else { return nil }
                return BoxMapPin(
                    id: box.id,
                    coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                    title: box.displayTitle,
                    color: box.isCompleted ? FBTheme.green : FBTheme.blue,
                    adbBox: box,
                    installation: nil
                )
            })
        }
        if showInstallMapPins {
            pins.append(contentsOf: store.installations.compactMap { inst in
                guard let lat = inst.latitude, let lon = inst.longitude else { return nil }
                return BoxMapPin(
                    id: inst.id,
                    coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                    title: inst.room?.isEmpty == false ? "\(inst.room!) · \(inst.macAddress.suffix(5))" : String(inst.macAddress.suffix(8)),
                    color: FBTheme.amber,
                    adbBox: nil,
                    installation: inst
                )
            })
        }
        return pins
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [FBTheme.canvas, FBTheme.canvasAccent, FBTheme.canvas],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar

                ScrollView {
                    LazyVStack(spacing: 12) {
                        switch selectedTab {
                        case .connect:
                            connectTabContent
                        case .command:
                            commandTabContent
                        case .utilities:
                            utilitiesTabContent
                        case .install:
                            installTabContent
                        case .backup:
                            backupTabContent
                        case .about:
                            aboutTabContent
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 76)
                }
                .scrollDismissesKeyboard(.interactively)
                .contentShape(Rectangle())
                .onTapGesture { hideKeyboard() }
            }

            if !isKeyboardVisible {
                bottomDock
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let actionItem = selectedInstallForAction {
                installActionSheetOverlay(item: actionItem)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .zIndex(80)
            }

            if let toast = toastItem {
                VStack {
                    toastBannerView(toast)
                    Spacer()
                }
                .padding(.top, 56)
                .padding(.horizontal, 14)
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(99)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: toastItem)
        .animation(.spring(response: 0.28, dampingFraction: 0.86), value: selectedInstallForAction?.id)
        .ignoresSafeArea(.container, edges: .bottom)
        .preferredColorScheme(isDarkMode ? .dark : .light)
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
            store.currentActorName = teamSync.effectiveActorName
            teamSync.setAutoFlushHandler { [weak store] in
                guard let store else { return }
                _ = await teamSync.syncNow(store: store, silent: true)
            }
            if teamSync.isConfigured && teamSync.isInTeam {
                Task { _ = await teamSync.syncNow(store: store, silent: true) }
            }
            teamSync.startAutoPolling(store: store)
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { _ in
                withAnimation(.easeOut(duration: 0.18)) { isKeyboardVisible = true }
            }
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
                withAnimation(.easeOut(duration: 0.18)) { isKeyboardVisible = false }
            }
            Task { _ = await locationService.requestCurrentLocation() }
        }
        .alert("Đổi tên thiết bị", isPresented: Binding(
            get: { renamingBox != nil },
            set: { if !$0 { renamingBox = nil } }
        )) {
            TextField("Tên gợi nhớ", text: $renameText)
            Button("Hủy", role: .cancel) { renamingBox = nil }
            Button("Lưu") {
                if let box = renamingBox { store.rename(box, to: renameText); showToast("Đã đổi tên thiết bị thành \(renameText)") }
                renamingBox = nil
            }
        }
        .alert("Ghi chú cho Box", isPresented: Binding(
            get: { notingBox != nil },
            set: { if !$0 { notingBox = nil } }
        )) {
            TextField("VD: Phòng khách tầng 1", text: $noteText)
            Button("Hủy", role: .cancel) { notingBox = nil }
            Button("Lưu") {
                if let box = notingBox { store.updateNote(box, note: noteText); showToast("Đã lưu ghi chú cho Box") }
                notingBox = nil
            }
        }
        .alert("Thêm phím tắt lệnh ADB", isPresented: $showAddMacro) {
            TextField("Tên nút (VD: Xóa cache YT)", text: $newMacroTitle)
            TextField("Lệnh shell (VD: pm clear ...)", text: $newMacroCommand)
            Button("Hủy", role: .cancel) {
                newMacroTitle = ""
                newMacroCommand = ""
            }
            Button("Lưu") {
                store.addMacro(title: newMacroTitle, command: newMacroCommand)
                showToast("Đã thêm phím tắt \(newMacroTitle)")
                newMacroTitle = ""
                newMacroCommand = ""
            }
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .confirmationDialog("Khôi phục danh sách Box", isPresented: $showRestoreChoice, titleVisibility: .visible) {
            Button("Gộp thêm vào danh sách hiện tại") { applyRestore(replaceAll: false) }
            Button("Thay thế toàn bộ danh sách", role: .destructive) { applyRestore(replaceAll: true) }
            Button("Hủy", role: .cancel) { pendingRestoreData = nil }
        } message: {
            Text("Chọn cách nhập file sao lưu JSON vào ứng dụng.")
        }
        .sheet(item: $shareItem) { item in
            ActivityView(activityItems: [item.url])
        }
        .sheet(isPresented: $showCameraPicker) {
            LiveMACScannerSheet { detected in
                installMAC = detected
                showNotice("Đã quét thấy MAC", "Địa chỉ MAC đã tự động điền: \(detected)")
            }
        }
        .sheet(isPresented: $showPhotoPicker) {
            ImagePickerSheet(sourceType: .photoLibrary) { image in
                handlePickedMACImage(image)
            }
        }
        .alert("Xác nhận xoá dữ liệu ứng dụng", isPresented: Binding(
            get: { pendingClearPkg != nil },
            set: { if !$0 { pendingClearPkg = nil } }
        )) {
            Button("Hủy", role: .cancel) { pendingClearPkg = nil }
            Button("Xoá dữ liệu", role: .destructive) {
                if let pkg = pendingClearPkg {
                    pendingClearPkg = nil
                    Task {
                        let (ok, msg) = await adb.clearAppData(pkg)
                        showNotice(ok ? "Xoá dữ liệu thành công" : "Xoá dữ liệu thất bại", msg, style: ok ? .success : .error)
                    }
                }
            }
        } message: {
            Text("Toàn bộ dữ liệu và tài khoản đã đăng nhập trong \(pendingClearPkg ?? "") sẽ bị xoá sạch.")
        }
        .alert(pendingPowerAction?.rawValue ?? "Xác nhận nguồn", isPresented: Binding(
            get: { pendingPowerAction != nil },
            set: { if !$0 { pendingPowerAction = nil } }
        )) {
            Button("Hủy", role: .cancel) { pendingPowerAction = nil }
            Button("Thực hiện", role: .destructive) {
                if let action = pendingPowerAction {
                    pendingPowerAction = nil
                    Task {
                        let result: (Bool, String)
                        switch action {
                        case .reboot: result = await adb.rebootBox()
                        case .recovery: result = await adb.rebootRecovery()
                        case .screenPower: result = await adb.toggleScreenPower()
                        }
                        showNotice(result.0 ? "Đã gửi lệnh nguồn" : "Thất bại", result.1, style: result.0 ? .success : .error)
                    }
                }
            }
        } message: {
            Text(pendingPowerAction?.detail ?? "")
        }
        .sheet(isPresented: $showInstallHistorySheet) {
            installHistorySheet
        }
        .sheet(item: $editingInstallMode, onDismiss: { editingInstallTarget = nil }) { mode in
            if let target = editingInstallTarget {
                installEditSheet(target: target, mode: mode)
            }
        }
        .alert("Cảnh báo trùng địa chỉ MAC", isPresented: Binding(
            get: { pendingDuplicateInstall != nil },
            set: { if !$0 { pendingDuplicateInstall = nil } }
        )) {
            Button("Hủy", role: .cancel) { pendingDuplicateInstall = nil }
            Button("Vẫn lưu bản ghi") {
                if let item = pendingDuplicateInstall {
                    pendingDuplicateInstall = nil
                    commitInstallation(item)
                }
            }
        } message: {
            let mac = pendingDuplicateInstall?.macAddress ?? ""
            let dupCount = store.findDuplicateInstallations(for: mac).count
            Text("MAC \(mac) đã xuất hiện trong \(dupCount) bản ghi trước đó. Bạn có chắc vẫn muốn lưu mới không?")
        }
        .alert("Xác nhận gỡ ứng dụng", isPresented: Binding(
            get: { pendingUninstallPkg != nil },
            set: { if !$0 { pendingUninstallPkg = nil } }
        )) {
            Button("Hủy", role: .cancel) { pendingUninstallPkg = nil }
            Button("Gỡ cài đặt", role: .destructive) {
                if let pkg = pendingUninstallPkg {
                    pendingUninstallPkg = nil
                    Task {
                        let (ok, msg) = await adb.uninstallApp(pkg)
                        showNotice(ok ? "Gỡ ứng dụng thành công" : "Gỡ ứng dụng thất bại", msg, style: ok ? .success : .error)
                    }
                }
            }
        } message: {
            Text("Bạn có chắc muốn gỡ cài đặt \(pendingUninstallPkg ?? "") khỏi Android Box?")
        }
        .alert("Cài đặt tvOS / tvMacOS Launcher", isPresented: $showConfirmInstallTVOS) {
            Button("Hủy", role: .cancel) {}
            Button("Tải & Cài ngay") {
                Task {
                    let (ok, msg) = await adb.installTVOSLauncher(
                        disableCurrentHome: disableDefaultLaunchersOnSwitch,
                        grantOptionalPermissions: grantTVOSOptionalPermissions
                    )
                    showNotice(
                        ok ? "Cài tvOS / tvMacOS thành công" : "Cài tvOS / tvMacOS thất bại",
                        msg,
                        style: ok ? .success : .error
                    )
                }
            }
        } message: {
            let current = adb.currentLauncher.isEmpty ? "sẽ tự động quét trước khi tắt" : adb.currentLauncher
            Text("App sẽ tải bản mới nhất từ GitHub (techgenius1/tvOS-Launcher), cài đặt lên Box, xác định Launcher gốc (\(current)) rồi đặt tvOS / tvMacOS làm Home mặc định.")
        }
        .alert("Gỡ tvOS-Launcher & khôi phục gốc?", isPresented: $showConfirmRestoreTVOS) {
            Button("Hủy", role: .cancel) {}
            Button("Khôi phục & Gỡ", role: .destructive) {
                Task {
                    let (ok, msg) = await adb.uninstallTVOSLauncherAndRestore()
                    showNotice(
                        ok ? "Đã khôi phục Launcher gốc" : "Khôi phục thất bại",
                        msg,
                        style: ok ? .success : .error
                    )
                }
            }
        } message: {
            Text("Sẽ bật lại các Launcher gốc (com.android.launcher, com.oranth.*) và gỡ com.techgenius.tvoslauncher khỏi Box.")
        }
        .fileImporter(
            isPresented: $showTVOSLocalAPKImporter,
            allowedContentTypes: [.data, .item],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let fileName = url.lastPathComponent
                Task {
                    let loadResult: Result<Data, Error> = await Task.detached(priority: .userInitiated) {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        return Result { try Data(contentsOf: url) }
                    }.value
                    switch loadResult {
                    case .success(let data):
                        let (ok, msg) = await adb.installTVOSLauncherFromLocalAPK(
                            data: data,
                            fileName: fileName,
                            disableCurrentHome: disableDefaultLaunchersOnSwitch,
                            grantOptionalPermissions: grantTVOSOptionalPermissions
                        )
                        showNotice(
                            ok ? "Cài tvOS / tvMacOS thành công" : "Cài tvOS / tvMacOS thất bại",
                            msg,
                            style: ok ? .success : .error
                        )
                    case .failure(let err):
                        showNotice("Không đọc được tệp APK", err.localizedDescription, style: .error)
                    }
                }
            case .failure(let error):
                showToast("Không mở được bộ chọn tệp: \(error.localizedDescription)", style: .error)
            }
        }
        .alert("Xác nhận đổi Launcher mặc định", isPresented: Binding(
            get: { pendingLauncher != nil },
            set: { if !$0 { pendingLauncher = nil } }
        )) {
            Button("Hủy", role: .cancel) { pendingLauncher = nil }
            Button("Chạy lệnh đổi") {
                if let target = pendingLauncher {
                    pendingLauncher = nil
                    let shouldDisable = disableDefaultLaunchersOnSwitch
                    Task {
                        let (ok, msg) = await adb.setDefaultLauncher(component: target.component, disableDefaults: shouldDisable)
                        showNotice(ok ? "Đổi Launcher thành công" : "Đổi Launcher thất bại", msg, style: ok ? .success : .error)
                    }
                }
            }
        } message: {
            let target = pendingLauncher?.component ?? ""
            let targetPkg = pendingLauncher?.packageName ?? ""
            let cur = adb.currentLauncher.isEmpty ? "(sẽ tự dò trước khi tắt)" : adb.currentLauncher
            let cmds = (disableDefaultLaunchersOnSwitch ? ADBService.defaultLauncherPackages.filter { $0 != targetPkg }.map { "adb shell pm disable-user --user 0 \($0)" } : []) + ["adb shell cmd package set-home-activity \(target)"]
            Text("Launcher đang chạy: \(cur)\n\n" + cmds.joined(separator: "\n"))
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let didStart = url.startAccessingSecurityScopedResource()
                defer { if didStart { url.stopAccessingSecurityScopedResource() } }
                do {
                    pendingRestoreData = try Data(contentsOf: url)
                    showRestoreChoice = true
                } catch {
                    showNotice("Không đọc được file", error.localizedDescription)
                }
            case .failure(let error):
                showNotice("Lỗi chọn file", error.localizedDescription)
            }
        }
        .fileImporter(
            isPresented: $showAPKImporter,
            allowedContentTypes: [.data, .item],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                guard !urls.isEmpty else { return }
                showToast("Đang đọc \(urls.count) file APK đã chọn…", style: .info)
                Task {
                    let loaded = await Task.detached(priority: .userInitiated) { () -> ([(name: String, data: Data)], [String]) in
                        var items: [(name: String, data: Data)] = []
                        var readErrors: [String] = []
                        for url in urls {
                            let name = url.lastPathComponent
                            guard url.pathExtension.lowercased() == "apk" else {
                                readErrors.append("\(name): Không phải tệp .apk")
                                continue
                            }
                            let didStart = url.startAccessingSecurityScopedResource()
                            defer { if didStart { url.stopAccessingSecurityScopedResource() } }
                            do {
                                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                                items.append((name: name, data: data))
                            } catch {
                                readErrors.append("\(name): \(error.localizedDescription)")
                            }
                        }
                        return (items, readErrors)
                    }.value

                    let items = loaded.0
                    let readErrors = loaded.1
                    guard !items.isEmpty else {
                        showNotice("Không đọc được file APK", readErrors.joined(separator: "\n"), style: .error)
                        return
                    }
                    let (okCount, failCount, summary) = await adb.installMultipleAPKs(items: items)
                    let title = failCount == 0 ? "Cài APK thành công (\(okCount)/\(items.count))" : "Kết quả cài APK (\(okCount)/\(items.count))"
                    let finalMsg = readErrors.isEmpty ? summary : summary + "\n\nLỗi đọc file:\n" + readErrors.joined(separator: "\n")
                    showNotice(title, finalMsg, style: failCount == 0 ? .success : (okCount > 0 ? .warning : .error))
                }
            case .failure(let error):
                showNotice("Lỗi chọn file APK", error.localizedDescription, style: .error)
            }
        }

    }

    // MARK: - Helpers

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func showToast(_ message: String, style: ToastStyle = .success) {
        toastTask?.cancel()
        toastItem = ToastBanner(message: message, style: style)
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if !Task.isCancelled {
                toastItem = nil
            }
        }
    }

    private func toastBannerView(_ toast: ToastBanner) -> some View {
        HStack(spacing: 10) {
            Image(systemName: toast.style.icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
            Text(toast.message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(2)
            Spacer(minLength: 4)
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white.opacity(0.8))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(toast.style.color.opacity(0.95))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: Color.black.opacity(0.22), radius: 10, x: 0, y: 4)
        .onTapGesture {
            toastTask?.cancel()
            toastItem = nil
        }
    }

    private func inferToastStyle(from title: String) -> ToastStyle {
        let lower = title.lowercased()
        if lower.contains("lỗi") || lower.contains("thất bại") || lower.contains("không ") || lower.contains("thiếu") {
            return .error
        }
        if lower.contains("chưa") || lower.contains("cảnh báo") {
            return .warning
        }
        if lower.contains("thành công") || lower.contains("đã ") {
            return .success
        }
        return .info
    }

    private func showNotice(_ title: String, _ message: String, style: ToastStyle? = nil) {
        alertTitle = title
        alertMessage = message
        showAlert = true
        showToast("\(title): \(message)", style: style ?? inferToastStyle(from: title))
    }

    private func applyRestore(replaceAll: Bool) {
        guard let data = pendingRestoreData else { return }
        pendingRestoreData = nil
        do {
            let count = try store.importBackupData(data, replaceAll: replaceAll)
            adb.log(.info, "Đã khôi phục \(count) box từ file sao lưu JSON.")
            showNotice("Khôi phục thành công", "Đã nhập \(count) Android Box (\(replaceAll ? "thay thế toàn bộ" : "gộp thêm")).")
        } catch {
            showNotice("File sao lưu không hợp lệ", error.localizedDescription)
        }
    }

    private func exportBackupJSON() {
        do {
            let data = try store.exportBackupData()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ADB-BOX-Backup-\(Self.fileDateStamp()).json")
            try data.write(to: url, options: .atomic)
            shareItem = ShareFileItem(url: url)
            adb.log(.info, "Đã tạo file sao lưu: \(url.lastPathComponent)")
            showToast("Đã tạo file sao lưu JSON")
        } catch {
            showNotice("Lỗi sao lưu", error.localizedDescription)
        }
    }

    private func exportCombinedExcelXLSX() {
        let data = store.exportCombinedWorkbookXLSXData(range: exportRange, customStart: exportCustomStart, customEnd: exportCustomEnd)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ADB-BOX-TongHop-3Sheet-\(Self.fileDateStamp()).xlsx")
        do {
            try data.write(to: url, options: .atomic)
            shareItem = ShareFileItem(url: url)
            adb.log(.info, "Đã xuất file Excel gộp 3 sheet: \(url.lastPathComponent)")
            showToast("Đã xuất Excel gộp 3 sheet (.xlsx)")
        } catch {
            showNotice("Lỗi xuất Excel gộp", error.localizedDescription, style: .error)
        }
    }

    private func exportExcelCSV() {
        let data = store.exportExcelXLSXData(range: exportRange, customStart: exportCustomStart, customEnd: exportCustomEnd)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ADB-BOX-BaoCao-\(Self.fileDateStamp()).xlsx")
        do {
            try data.write(to: url, options: .atomic)
            shareItem = ShareFileItem(url: url)
            adb.log(.info, "Đã xuất báo cáo Excel .xlsx (\(exportRange.rawValue)): \(url.lastPathComponent)")
            showToast("Đã xuất báo cáo Excel ADB (.xlsx)")
        } catch {
            showNotice("Lỗi xuất Excel", error.localizedDescription)
        }
    }

    private func connectAndTrack(_ box: AndroidBox) {
        var boxToSave = box
        if let lat = locationService.lastLatitude, let lon = locationService.lastLongitude {
            boxToSave.latitude = lat
            boxToSave.longitude = lon
            if let addr = locationService.lastAddress, !addr.isEmpty {
                boxToSave.locationName = addr
            }
        }
        let savedBox = store.upsert(boxToSave)

        // Lấy GPS ngầm không chặn kết nối
        Task {
            if let loc = await locationService.requestCurrentLocation() {
                store.updateLocation(for: savedBox, latitude: loc.latitude, longitude: loc.longitude, address: loc.address)
            }
        }

        // Kết nối ADB và tự động lấy địa chỉ MAC của Box
        Task {
            let ok = await adb.connect(to: savedBox)
            if ok {
                if let mac = await adb.fetchMACAddress() {
                    store.updateMAC(for: savedBox, mac: mac)
                }
                showToast("Đã kết nối ADB tới \(savedBox.host)")
                selectedTab = .command
            } else {
                showToast("Kết nối ADB thất bại: \(adb.lastError ?? savedBox.host)", style: .error)
            }
        }
    }

    private func runBatchAll() {
        let targets: [AndroidBox]
        if !scanner.results.isEmpty {
            targets = scanner.results.map { item in
                let existing = store.boxes.first(where: { $0.host == item.host && $0.port == item.port })
                return existing ?? AndroidBox(nickname: "Box \(item.host)", host: item.host, port: item.port)
            }
        } else {
            targets = store.boxes
        }
        guard !targets.isEmpty else { return }

        for box in targets {
            var copy = box
            if let lat = locationService.lastLatitude, let lon = locationService.lastLongitude {
                copy.latitude = lat
                copy.longitude = lon
                if let addr = locationService.lastAddress, !addr.isEmpty {
                    copy.locationName = addr
                }
            }
            store.upsert(copy)
        }

        selectedTab = .command; commandSubTab = .logs
        Task {
            await adb.runBatchMuteYouTube(boxes: targets) { box, ok, mac in
                if let mac { store.updateMAC(for: box, mac: mac) }
                if ok { store.markCompleted(box, note: "Đã tắt YT đọc") }
            }
        }
    }

    private func centerMapOnPins() {
        guard let first = mapPins.first else { return }
        mapRegion = MKCoordinateRegion(
            center: first.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
        )
    }

    private static func fileDateStamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        return f.string(from: Date())
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.04, green: 0.11, blue: 0.14), Color.black],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 38, height: 38)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [Color(red: 0.15, green: 0.90, blue: 0.60), FBTheme.blue],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.4
                            )
                    )
                    .shadow(color: Color(red: 0.15, green: 0.90, blue: 0.60).opacity(0.25), radius: 6, x: 0, y: 2)
                Text("DTS")
                    .font(.system(size: 12.5, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, Color(red: 0.25, green: 0.95, blue: 0.68)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .tracking(-0.2)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("DTS")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(FBTheme.blue)
                HStack(spacing: 5) {
                    Circle()
                        .fill(isConnected ? FBTheme.green : FBTheme.textSecondary.opacity(0.45))
                        .frame(width: 7, height: 7)
                    Text(adb.isBatchRunning ? adb.batchProgressText : adb.statusText)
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
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle().fill(FBTheme.border).frame(height: 0.8)
        }
    }

    // MARK: - Bottom Dock

    private var bottomDock: some View {
        HStack(spacing: 2) {
            ForEach(DockTab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selectedTab = tab
                        if tab == .backup && backupSubTab == .map {
                            centerMapOnPins()
                        }
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 15, weight: active ? .bold : .medium))
                        Text(tab.rawValue)
                            .font(.system(size: 8.5, weight: active ? .bold : .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundColor(active ? .white : FBTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        active
                        ? AnyShapeStyle(LinearGradient(colors: [FBTheme.blue, Color(red: 0.051, green: 0.373, blue: 0.820)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        : AnyShapeStyle(Color.clear)
                    )
                    .clipShape(Capsule())
                    .shadow(color: active ? FBTheme.blue.opacity(0.32) : .clear, radius: 6, x: 0, y: 2)
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 14)
        .background(.ultraThinMaterial)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .overlay(alignment: .top) {
            Rectangle().fill(FBTheme.border).frame(height: 0.8)
        }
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
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Phím tắt nhanh")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Text(isConnected ? "Đã nối \(adb.connectedBox?.address ?? "")" : "Tự nối B1 rồi chạy B2")
                    .font(.system(size: 11))
                    .foregroundColor(FBTheme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)

            if scanner.results.count > 1 || store.boxes.count > 1 {
                Button {
                    runBatchAll()
                } label: {
                    Text(adb.isBatchRunning ? "Đang chạy…" : "Tất cả")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(FBTheme.blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(FBTheme.blueSoft)
                        .clipShape(Capsule())
                }
                .disabled(adb.isBatchRunning || adb.isExecuting)
            }

            muteYouTubePillButton
        }
        .fbCardStyle()
    }

    private var muteYouTubePillButton: some View {
        Button {
            Task {
                let target = targetBoxForShortcut
                let ok = await adb.runMuteYouTubeReading(targetBox: target)
                if ok, let box = adb.connectedBox ?? target {
                    store.markCompleted(box, note: "Đã tắt YT đọc")
                    if let mac = await adb.fetchMACAddress() {
                        store.updateMAC(for: box, mac: mac)
                    }
                }
                selectedTab = .command; commandSubTab = .logs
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
        .disabled(adb.isExecuting || adb.isConnecting || adb.isBatchRunning)
        .opacity((adb.isExecuting || adb.isConnecting || adb.isBatchRunning) ? 0.65 : 1)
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

            // Nhận diện tự động chế độ mạng: Phát Wi-Fi (Hotspot) / Bắt Wi-Fi / 4G-5G
            HStack(spacing: 8) {
                let modeColor: Color = scanner.connectionMode == .hotspot ? FBTheme.green : (scanner.connectionMode == .wifi ? FBTheme.blue : FBTheme.amber)
                let modeIcon: String = scanner.connectionMode == .hotspot ? "personalhotspot" : (scanner.connectionMode == .wifi ? "wifi" : "antenna.radiowaves.left.and.right.slash")
                HStack(spacing: 5) {
                    Image(systemName: modeIcon)
                        .font(.system(size: 11.5, weight: .bold))
                    Text(scanner.connectionMode.rawValue)
                        .font(.system(size: 11, weight: .bold))
                        .lineLimit(1)
                }
                .foregroundColor(modeColor)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(modeColor.opacity(0.14))
                .clipShape(Capsule())

                if let ip = scanner.detectedLocalIP {
                    Text(ip)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(FBTheme.textSecondary)
                }
                Spacer()
            }

            if scanner.hasBothHotspotAndWifi {
                HStack(spacing: 6) {
                    Button {
                        scanner.switchScanTarget(toHotspot: true)
                        manualHost = scanner.defaultManualIPPrefix
                    } label: {
                        Text("Quét Hotspot (172.20.10.x)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(scanner.connectionMode == .hotspot ? .white : FBTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(scanner.connectionMode == .hotspot ? FBTheme.green : FBTheme.inputBg)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    Button {
                        scanner.switchScanTarget(toHotspot: false)
                        manualHost = scanner.defaultManualIPPrefix
                    } label: {
                        Text("Quét Wi-Fi (\(scanner.wifiInfo?.subnetPrefix ?? "en0").x)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(scanner.connectionMode == .wifi ? .white : FBTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(scanner.connectionMode == .wifi ? FBTheme.blue : FBTheme.inputBg)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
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
                ProgressView(value: scanner.progress).tint(FBTheme.blue)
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
                    connectAndTrack(box)
                } label: {
                    HStack(spacing: 5) {
                        if adb.isConnecting {
                            ProgressView().tint(.white).scaleEffect(0.8)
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
                        connectAndTrack(AndroidBox(nickname: "Box \(item.host)", host: item.host, port: item.port))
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
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Danh sách Box (\(store.completedCount)/\(store.boxes.count) xong)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Text("\(store.macCount) MAC")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(FBTheme.blue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(FBTheme.blueSoft)
                    .clipShape(Capsule())
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.textSecondary)
                TextField("Tìm tên, IP, MAC, địa chỉ…", text: $searchText)
                    .font(.system(size: 13))
                    .autocorrectionDisabled()
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(FBTheme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(FBTheme.inputBg)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            HStack(spacing: 6) {
                ForEach(BoxFilter.allCases) { f in
                    let active = boxFilter == f
                    Button { boxFilter = f } label: {
                        Text(f.rawValue)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(active ? .white : FBTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(active ? FBTheme.blue : FBTheme.inputBg)
                            .clipShape(Capsule())
                    }
                }
            }

            if filteredBoxes.isEmpty {
                Text("Không có Box nào khớp bộ lọc.")
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(filteredBoxes) { box in
                    savedBoxRow(box)
                }
            }
        }
        .fbCardStyle()
    }

    private func savedBoxRow(_ box: AndroidBox) -> some View {
        let isActive = adb.connectedBox?.address == box.address
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(isActive ? FBTheme.green : FBTheme.border)
                    .frame(width: 9, height: 9)

                VStack(alignment: .leading, spacing: 1) {
                    Text(box.displayTitle)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                    Text(box.address)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(FBTheme.textSecondary)
                }

                Spacer()

                Button { store.toggleCompleted(box); showToast(box.isCompleted ? "Đã đánh dấu Chưa làm" : "Đã đánh dấu Đã làm", style: .info) } label: {
                    Text(box.isCompleted ? "Đã làm" : "Chưa làm")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(box.isCompleted ? FBTheme.green : FBTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(box.isCompleted ? FBTheme.greenSoft : FBTheme.inputBg)
                        .clipShape(Capsule())
                }

                Button(isActive ? "Đang nối" : "Kết nối") {
                    connectAndTrack(box)
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(isActive ? FBTheme.green : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isActive ? FBTheme.greenSoft : FBTheme.blue)
                .clipShape(Capsule())
            }

            if let mac = box.macAddress, !mac.isEmpty {
                Label("MAC: \(mac)", systemImage: "barcode")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(FBTheme.textPrimary)
            }

            if let note = box.note, !note.isEmpty {
                Text("Ghi chú: \(note)")
                    .font(.system(size: 11))
                    .foregroundColor(FBTheme.textSecondary)
            }

            HStack(spacing: 8) {
                if let label = box.locationName ?? box.coordinateText {
                    Label(label, systemImage: "mappin.and.ellipse")
                        .font(.system(size: 11))
                        .foregroundColor(FBTheme.blue)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
            }

            HStack(spacing: 8) {
                if let url = box.mapsURL {
                    Button { UIApplication.shared.open(url) } label: {
                        Label("Mở Maps", systemImage: "map.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(FBTheme.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(FBTheme.greenSoft)
                            .clipShape(Capsule())
                    }
                }

                Spacer()

                Button {
                    notingBox = box
                    noteText = box.note ?? ""
                } label: {
                    Image(systemName: "note.text")
                        .font(.system(size: 13))
                        .foregroundColor(FBTheme.textSecondary)
                        .padding(5)
                }

                Button {
                    renamingBox = box
                    renameText = box.displayTitle
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 13))
                        .foregroundColor(FBTheme.textSecondary)
                        .padding(5)
                }

                Button { store.remove(box) } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundColor(FBTheme.red)
                        .padding(5)
                }
            }
        }
        .padding(10)
        .background(FBTheme.inputBg.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Tab 2: Lệnh

    @ViewBuilder
    private var commandTabContent: some View {
        HStack(spacing: 6) {
            ForEach(CommandSubTab.allCases) { sub in
                let active = commandSubTab == sub
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        commandSubTab = sub
                    }
                } label: {
                    Text(sub.rawValue)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(active ? .white : FBTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(active ? FBTheme.blue : FBTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(active ? FBTheme.blue : FBTheme.border, lineWidth: 1)
                        )
                }
            }
        }

        switch commandSubTab {
        case .shell:
            terminalCard
            macrosCard
            liveOutputCard
            if !adb.commandHistory.isEmpty {
                commandHistoryCard
            }
        case .tools:
            toolsTabContent
        case .apps:
            appsTabContent
        case .logs:
            logsTabContent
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
                    Image(systemName: "lock.fill").font(.system(size: 12))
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
        }
        .fbCardStyle()
    }

    private var macrosCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Phím tắt lệnh tùy chỉnh", systemImage: "bolt.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Button { showAddMacro = true } label: {
                    Label("Thêm", systemImage: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(FBTheme.blue)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(FBTheme.blueSoft)
                        .clipShape(Capsule())
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(store.macros) { macro in
                        HStack(spacing: 4) {
                            Button(macro.title) {
                                commandText = macro.command
                                if isConnected {
                                    Task { await adb.execute(macro.command) }
                                }
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(FBTheme.blue)

                            Button {
                                store.removeMacro(macro)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(FBTheme.textSecondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(FBTheme.blueSoft)
                        .clipShape(Capsule())
                    }
                }
            }
        }
        .fbCardStyle()
    }

    // MARK: - Tab con Công cụ: Chẩn đoán sức khoẻ Box & Cài nhanh APK

    @ViewBuilder
    private var toolsTabContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Chẩn đoán sức khoẻ Box", systemImage: "heart.text.square.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Button {
                    Task { _ = await adb.fetchHealthReport() }
                } label: {
                    HStack(spacing: 5) {
                        if adb.isCheckingHealth {
                            ProgressView().tint(.white).scaleEffect(0.75)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(adb.isCheckingHealth ? "Đang đo…" : "Kiểm tra")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(isConnected ? FBTheme.blue : FBTheme.textSecondary.opacity(0.4))
                    .clipShape(Capsule())
                }
                .disabled(!isConnected || adb.isCheckingHealth)
            }

            if let info = adb.healthInfo {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    healthTile(title: "Model", value: info.model, icon: "tv.fill", color: FBTheme.blue)
                    healthTile(title: "Phiên bản", value: info.androidVersion, icon: "gearshape.fill", color: FBTheme.green)
                    healthTile(title: "Nhiệt độ CPU", value: info.cpuTemp, icon: "thermometer.medium", color: FBTheme.amber)
                    healthTile(title: "Uptime", value: info.uptime, icon: "clock.fill", color: FBTheme.blue)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Label("RAM: \(info.ramSummary)", systemImage: "memorychip.fill")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(FBTheme.textPrimary)
                    Label("Bộ nhớ /data: \(info.storageSummary)", systemImage: "internaldrive.fill")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundColor(FBTheme.textPrimary)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                Text(isConnected ? "Bấm Kiểm tra để xem Model, Android, Nhiệt độ CPU, RAM, Bộ nhớ và Uptime của Box." : "Hãy kết nối ADB ở mục Kết nối trước.")
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.textSecondary)
            }
        }
        .fbCardStyle()

        // Nguồn & Khởi động Box (Mục 3)
        VStack(alignment: .leading, spacing: 10) {
            Label("Nguồn & Khởi động Box", systemImage: "power.circle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            HStack(spacing: 8) {
                Button { pendingPowerAction = .reboot } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise.circle.fill").font(.system(size: 18))
                        Text("Reboot").font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundColor(FBTheme.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .disabled(!isConnected)

                Button { pendingPowerAction = .recovery } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "wrench.adjustable.fill").font(.system(size: 18))
                        Text("Recovery").font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundColor(FBTheme.amber)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(FBTheme.amber.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .disabled(!isConnected)

                Button { pendingPowerAction = .screenPower } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "moon.zzz.fill").font(.system(size: 18))
                        Text("Tắt/Bật màn").font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundColor(FBTheme.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(FBTheme.red.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .disabled(!isConnected)
            }
        }
        .fbCardStyle()

        // Đồng bộ thời gian & múi giờ
        VStack(alignment: .leading, spacing: 10) {
            Label("Đồng bộ thời gian & múi giờ", systemImage: "clock.badge.checkmark.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            Text("Lấy giờ và múi giờ hiện tại từ iPhone (\(TimeZone.current.identifier)) đẩy sang Android Box để tránh lỗi lệch giờ/HTTPS.")
                .font(.system(size: 12))
                .foregroundColor(FBTheme.textSecondary)

            Button {
                Task {
                    let (ok, msg) = await adb.syncTimeFromDevice()
                    showNotice(ok ? "Đồng bộ thời gian thành công" : "Đồng bộ thời gian thất bại", msg, style: ok ? .success : .error)
                }
            } label: {
                HStack(spacing: 6) {
                    if adb.isSyncingTime {
                        ProgressView().tint(.white).scaleEffect(0.8)
                    } else {
                        Image(systemName: "clock.arrow.2.circlepath")
                    }
                    Text(adb.isSyncingTime ? "Đang đồng bộ…" : "Đồng bộ giờ ngay từ iPhone")
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(isConnected ? FBTheme.blue : FBTheme.textSecondary.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .disabled(!isConnected || adb.isSyncingTime)
        }
        .fbCardStyle()

        // Cài nhiều APK từ iPhone
        VStack(alignment: .leading, spacing: 10) {
            Label("Cài nhanh 1 hoặc nhiều APK", systemImage: "arrow.down.app.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            Text("Chọn 1 hoặc nhiều tệp .apk cùng lúc trong ứng dụng Tệp trên iPhone, app sẽ lần lượt đẩy lên Box và chạy pm install -r -d.")
                .font(.system(size: 12))
                .foregroundColor(FBTheme.textSecondary)

            if adb.isInstallingAPK {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.85)
                    Text(adb.apkProgressText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.blue)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FBTheme.blueSoft)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Button {
                showAPKImporter = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder.badge.plus")
                    Text("Chọn file .apk (nhiều file) & cài lên Box")
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(isConnected ? FBTheme.green : FBTheme.textSecondary.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .disabled(!isConnected || adb.isInstallingAPK)
        }
        .fbCardStyle()

        // Lối tắt sang tab Tiện ích
        Button {
            withAnimation(.easeOut(duration: 0.16)) { selectedTab = .utilities }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(FBTheme.blue)
                    .frame(width: 34, height: 34)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text("tvOS / tvMacOS, Đổi Launcher & CleanYourTV")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                    Text("Đã tách sang tab Tiện ích riêng để dễ thao tác")
                        .font(.system(size: 11.5))
                        .foregroundColor(FBTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(FBTheme.textSecondary)
            }
            .padding(12)
            .fbCardStyle()
        }
    }

    // MARK: - Tab 3: Tiện ích (tvOS / tvMacOS Launcher, Đổi Launcher, CleanYourTV)

    @ViewBuilder
    private var utilitiesTabContent: some View {
        // tvOS / tvMacOS Launcher (techgenius1/tvOS-Launcher)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "appletv.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(
                        LinearGradient(
                            colors: [FBTheme.blue, Color(red: 0.051, green: 0.373, blue: 0.820)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 1) {
                    Text("tvOS / tvMacOS Launcher")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                    Text("techgenius1/tvOS-Launcher • Android 7.0+")
                        .font(.system(size: 11))
                        .foregroundColor(FBTheme.textSecondary)
                }
                Spacer()
                if !adb.tvOSLauncherLatestVersion.isEmpty {
                    Text(adb.tvOSLauncherLatestVersion)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(FBTheme.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(FBTheme.blueSoft)
                        .clipShape(Capsule())
                }
            }

            Text("Giao diện tvOS 26 / macOS Liquid Glass nhẹ mượt cho Android TV Box (chạy tốt trên TX3mini Android 7.1), có Control Center, widget tiếng Việt và CleanYourTV tích hợp. Tự tải bản mới nhất từ GitHub, cài đặt, xác định chuẩn Launcher gốc rồi mới chuyển Home mặc định.")
                .font(.system(size: 11.5))
                .foregroundColor(FBTheme.textSecondary)

            if !adb.currentLauncher.isEmpty {
                Text("Home hiện tại: \(adb.currentLauncher)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(FBTheme.green)
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FBTheme.greenSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            }

            VStack(spacing: 6) {
                Toggle(isOn: $disableDefaultLaunchersOnSwitch) {
                    Text("Tắt launcher gốc (xác định chuẩn trước khi tắt)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(FBTheme.textPrimary)
                }
                .tint(FBTheme.blue)

                Toggle(isOn: $grantTVOSOptionalPermissions) {
                    Text("Tự cấp quyền thông báo, Wi-Fi & nút nguồn")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(FBTheme.textPrimary)
                }
                .tint(FBTheme.blue)
            }

            if adb.isInstallingTVOSLauncher {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.85)
                    Text(adb.tvOSLauncherProgressText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.blue)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FBTheme.blueSoft)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            Button {
                showConfirmInstallTVOS = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.down.circle.fill")
                    Text(adb.isInstallingTVOSLauncher ? "Đang cài đặt…" : "Tải & Cài tvOS / tvMacOS Launcher")
                }
                .font(.system(size: 13.5, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(
                    isConnected && !adb.isInstallingTVOSLauncher
                    ? AnyShapeStyle(LinearGradient(colors: [FBTheme.blue, Color(red: 0.051, green: 0.373, blue: 0.820)], startPoint: .leading, endPoint: .trailing))
                    : AnyShapeStyle(FBTheme.textSecondary.opacity(0.4))
                )
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
            .disabled(!isConnected || adb.isInstallingTVOSLauncher)

            HStack(spacing: 8) {
                Button {
                    showTVOSLocalAPKImporter = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "folder.fill")
                        Text("Chọn file .apk sẵn")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(!isConnected || adb.isInstallingTVOSLauncher)

                Button {
                    showConfirmRestoreTVOS = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                        Text("Gỡ & Khôi phục gốc")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(FBTheme.red.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(!isConnected || adb.isInstallingTVOSLauncher)
            }
        }
        .fbCardStyle()

        // Đổi Launcher mặc định
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Đổi Launcher mặc định", systemImage: "house.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Button {
                    Task {
                        let (ok, msg) = await adb.fetchLaunchers()
                        showToast(msg, style: ok ? .success : .error)
                    }
                } label: {
                    Text(adb.isLoadingLaunchers ? "Đang quét…" : "Quét Launcher")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(isConnected ? FBTheme.blue : FBTheme.textSecondary.opacity(0.4))
                        .clipShape(Capsule())
                }
                .disabled(!isConnected || adb.isLoadingLaunchers)
            }

            if !adb.currentLauncher.isEmpty {
                Text("Hiện tại: \(adb.currentLauncher)")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(FBTheme.green)
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FBTheme.greenSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            }

            Toggle(isOn: $disableDefaultLaunchersOnSwitch) {
                Text("Tắt launcher gốc (com.android.launcher, com.oranth.*)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(FBTheme.textPrimary)
            }
            .tint(FBTheme.blue)

            if adb.launcherOptions.isEmpty {
                Text(isConnected ? "Bấm Quét Launcher để hiển thị các ứng dụng có Launcher trên Box." : "Hãy kết nối ADB trước.")
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.textSecondary)
            } else {
                ForEach(adb.launcherOptions) { option in
                    let isCurrent = option.component == adb.currentLauncher
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.packageName)
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(FBTheme.textPrimary)
                                .lineLimit(1)
                            Text(option.component)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundColor(FBTheme.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Button {
                            pendingLauncher = option
                        } label: {
                            Text(isCurrent ? "Đang dùng" : "Đặt mặc định")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(isCurrent ? FBTheme.green : FBTheme.blue)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(9)
                    .background(FBTheme.inputBg.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }

            Button {
                Task {
                    let (ok, msg) = await adb.enableDefaultLaunchers()
                    showNotice(ok ? "Đã bật lại Launcher gốc" : "Không bật lại được", msg, style: ok ? .success : .error)
                }
            } label: {
                Text("Bật lại Launcher gốc (khôi phục)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.amber)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(FBTheme.amber.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .disabled(!isConnected)
        }
        .fbCardStyle()

        // CleanYourTV (tùy biến cho Android TV Box)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("CleanYourTV (Android Box)", systemImage: "sparkles.tv.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Button {
                    Task {
                        let (ok, msg) = await adb.scanCleanYourTV()
                        showToast(msg, style: ok ? .success : .error)
                    }
                } label: {
                    Text(adb.isScanningCleanTV ? "Đang quét…" : "Quét rác / QC")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(isConnected ? FBTheme.blue : FBTheme.textSecondary.opacity(0.4))
                        .clipShape(Capsule())
                }
                .disabled(!isConnected || adb.isScanningCleanTV)
            }

            Text("Tùy biến từ Gathin23/cleanyourtv để chạy an toàn trên Android TV Box: tắt gói rác/quảng cáo/telemetry bằng pm disable-user (không root, không xoá hệ thống, khôi phục 1 chạm). Để thay giao diện Apple TV-style, cài file .apk launcher rồi chọn ở mục Đổi Launcher phía trên.")
                .font(.system(size: 11.5))
                .foregroundColor(FBTheme.textSecondary)

            if !adb.cleanTVItems.isEmpty {
                HStack(spacing: 8) {
                    Button("Chọn tất cả") { adb.setAllCleanTVSelected(true) }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(FBTheme.blue)
                    Button("Bỏ chọn") { adb.setAllCleanTVSelected(false) }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(FBTheme.textSecondary)
                    Spacer()
                    Text("Đã chọn \(adb.cleanTVItems.filter(\.isSelected).count)/\(adb.cleanTVItems.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(FBTheme.textSecondary)
                }

                ForEach(adb.cleanTVItems) { item in
                    Button {
                        adb.toggleCleanTVItem(item.packageName)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                                .font(.system(size: 16))
                                .foregroundColor(item.isSelected ? FBTheme.blue : FBTheme.textSecondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.packageName)
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundColor(FBTheme.textPrimary)
                                    .lineLimit(1)
                                Text(item.reason)
                                    .font(.system(size: 11))
                                    .foregroundColor(FBTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(8)
                        .background(FBTheme.inputBg.opacity(0.75))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }

                Button {
                    Task {
                        let (ok, msg) = await adb.applyCleanYourTV()
                        showNotice(ok ? "CleanYourTV hoàn tất" : "CleanYourTV thất bại", msg, style: ok ? .success : .error)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if adb.isRunningCleanTV {
                            ProgressView().tint(.white).scaleEffect(0.8)
                        } else {
                            Image(systemName: "wand.and.stars")
                        }
                        Text(adb.isRunningCleanTV ? "Đang dọn dẹp…" : "Tắt các gói đã chọn (CleanYourTV)")
                    }
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(isConnected ? FBTheme.green : FBTheme.textSecondary.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(!isConnected || adb.isRunningCleanTV)
            }

            if !adb.lastDisabledCleanTVPackages.isEmpty {
                Button {
                    Task {
                        let (ok, msg) = await adb.restoreCleanYourTV()
                        showNotice(ok ? "Đã khôi phục CleanYourTV" : "Khôi phục thất bại", msg, style: ok ? .success : .error)
                    }
                } label: {
                    Text("Khôi phục CleanYourTV (\(adb.lastDisabledCleanTVPackages.count) gói đã tắt)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.amber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(FBTheme.amber.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(!isConnected || adb.isRunningCleanTV)
            }
        }
        .fbCardStyle()

    }

    private func healthTile(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 11)).foregroundColor(color)
                Text(title).font(.system(size: 11, weight: .medium)).foregroundColor(FBTheme.textSecondary)
            }
            Text(value)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(FBTheme.inputBg)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Tab con Ứng dụng: Quản lý ứng dụng trên Box

    @ViewBuilder
    private var appsTabContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Ứng dụng trên Box", systemImage: "square.grid.2x2.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                Button {
                    Task {
                        let (ok, msg) = await adb.fetchInstalledApps()
                        showToast(msg, style: ok ? .success : .error)
                    }
                } label: {
                    Text(adb.isLoadingApps ? "Đang tải…" : "Làm mới")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(isConnected ? FBTheme.blue : FBTheme.textSecondary.opacity(0.4))
                        .clipShape(Capsule())
                }
                .disabled(!isConnected || adb.isLoadingApps)
            }

            HStack(spacing: 6) {
                ForEach(AppListCategory.allCases) { cat in
                    let count = cat == .user ? adb.installedApps.count : adb.systemApps.count
                    let active = appListCategory == cat
                    Button {
                        appListCategory = cat
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: cat == .user ? "app.badge.fill" : "gearshape.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text("\(cat.rawValue) (\(count))")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundColor(active ? .white : FBTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(active ? FBTheme.blue : FBTheme.inputBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundColor(FBTheme.textSecondary)
                TextField("Tìm tên package (vd: youtube, netflix…)", text: $appSearchText)
                    .font(.system(size: 12))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(FBTheme.inputBg)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            let sourceList = appListCategory == .user ? adb.installedApps : adb.systemApps
            let q = appSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let apps = q.isEmpty ? sourceList : sourceList.filter { $0.lowercased().contains(q) }

            if apps.isEmpty {
                Text(isConnected ? "Bấm Làm mới để liệt kê ứng dụng \(appListCategory == .user ? "cài đặt" : "hệ thống") trên Box." : "Hãy kết nối ADB trước.")
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.textSecondary)
                    .padding(.vertical, 10)
            } else {
                ForEach(apps, id: \.self) { pkg in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(pkg)
                                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                .foregroundColor(FBTheme.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(appListCategory == .user ? "Cài đặt" : "Hệ thống")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(appListCategory == .user ? FBTheme.blue : FBTheme.amber)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((appListCategory == .user ? FBTheme.blue : FBTheme.amber).opacity(0.14))
                                .clipShape(Capsule())
                        }
                        HStack(spacing: 6) {
                            appActionBtn("Mở", color: FBTheme.blue) {
                                Task {
                                    let (ok, msg) = await adb.openApp(pkg)
                                    showNotice(ok ? "Mở ứng dụng thành công" : "Mở ứng dụng thất bại", msg, style: ok ? .success : .error)
                                }
                            }
                            appActionBtn("Ép dừng", color: FBTheme.amber) {
                                Task {
                                    let (ok, msg) = await adb.forceStopApp(pkg)
                                    showNotice(ok ? "Ép dừng thành công" : "Ép dừng thất bại", msg, style: ok ? .success : .error)
                                }
                            }
                            appActionBtn("Xoá DL", color: FBTheme.textSecondary) {
                                pendingClearPkg = pkg
                            }
                            appActionBtn("Gỡ", color: FBTheme.red) {
                                pendingUninstallPkg = pkg
                            }
                        }
                    }
                    .padding(9)
                    .background(FBTheme.inputBg.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
        }
        .fbCardStyle()
    }

    private func appActionBtn(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(color)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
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
                        showNotice("Đã sao chép", "Nội dung phản hồi CMD đã nằm trong bộ nhớ tạm.")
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
                    showNotice("Đã sao chép", "Toàn bộ LogADB đã được sao chép.")
                } label: {
                    Text("Sao chép")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(FBTheme.blueSoft)
                        .clipShape(Capsule())
                }
                Button { adb.clearLogs() } label: {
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
                    Button { logFilter = filter } label: {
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

    // MARK: - Tab 4: Sao lưu, Excel & Bản đồ

    @ViewBuilder
    private var backupTabContent: some View {
        // Dashboard thống kê nhanh & tổng kết ca (copy Zalo/Telegram)
        VStack(alignment: .leading, spacing: 8) {
            let active = store.installations.filter { $0.actionType != .retrieve }
            let retrieved = store.installations.filter { $0.actionType == .retrieve }.count
            let todayCount = store.installations.filter { Date().timeIntervalSince($0.installedAt) <= 86400 }.count
            let weekCount = store.installations.filter { Date().timeIntervalSince($0.installedAt) <= 7 * 86400 }.count
            let groupedByMember = Dictionary(grouping: store.installationHistory) { ($0.updatedBy?.isEmpty == false ? $0.updatedBy! : "Ẩn danh") }
                .map { ($0.key, $0.value.count) }
                .sorted { $0.1 > $1.1 }

            Text("Thống kê nhanh & Tổng kết ca")
                .font(.system(size: 14.5, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)
            Text("Hôm nay: \(todayCount) • 7 ngày: \(weekCount) • Đã thu hồi: \(retrieved)")
                .font(.system(size: 12))
                .foregroundColor(FBTheme.textSecondary)

            ForEach(BoxServiceType.allCases) { svc in
                let c = active.filter { $0.service == svc }.count
                let ratio = active.isEmpty ? 0.0 : Double(c) / Double(active.count)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(svc.rawValue).font(.system(size: 11.5)).foregroundColor(FBTheme.textPrimary)
                        Spacer()
                        Text("\(c)").font(.system(size: 11.5, weight: .bold)).foregroundColor(FBTheme.blue)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(FBTheme.blueSoft).frame(height: 5)
                            Capsule().fill(FBTheme.blue).frame(width: geo.size.width * ratio, height: 5)
                        }
                    }.frame(height: 5)
                }
            }

            if !groupedByMember.isEmpty {
                Text("Hoạt động theo thành viên")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                    .padding(.top, 4)
                ForEach(groupedByMember.prefix(5), id: \.0) { name, cnt in
                    HStack {
                        Text(name).font(.system(size: 11.5)).foregroundColor(FBTheme.textSecondary)
                        Spacer()
                        Text("\(cnt) thao tác").font(.system(size: 11.5, weight: .semibold)).foregroundColor(FBTheme.textPrimary)
                    }
                }
            }

            Button {
                let df = DateFormatter()
                df.dateFormat = "dd/MM/yyyy HH:mm"
                var lines = [
                    "BÁO CÁO CA LÀM VIỆC DTS (\(df.string(from: .now)))",
                    "- Hôm nay: \(todayCount) | 7 ngày: \(weekCount) | Tổng: \(store.installations.count)",
                    "- Đang chạy: \(active.count) | Đã thu hồi: \(retrieved)",
                    "Theo dịch vụ:"
                ]
                for svc in BoxServiceType.allCases {
                    lines.append("• \(svc.rawValue): \(active.filter { $0.service == svc }.count)")
                }
                if !groupedByMember.isEmpty {
                    lines.append("Theo thành viên:")
                    for (name, cnt) in groupedByMember.prefix(5) {
                        lines.append("• \(name): \(cnt) thao tác")
                    }
                }
                UIPasteboard.general.string = lines.joined(separator: "\n")
                showToast("Đã sao chép tổng kết ca làm việc", style: .success)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.doc.fill")
                    Text("Copy tổng kết ca (Zalo / Telegram)")
                }
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(FBTheme.blue)
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
            .padding(.top, 4)
        }
        .fbCardStyle()

        HStack(spacing: 6) {
            ForEach(BackupSubTab.allCases) { sub in
                let active = backupSubTab == sub
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        backupSubTab = sub
                        if sub == .map { centerMapOnPins() }
                    }
                } label: {
                    Text(sub.rawValue)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(active ? .white : FBTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(active ? FBTheme.blue : FBTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(active ? FBTheme.blue : FBTheme.border, lineWidth: 1)
                        )
                }
            }
        }

        if backupSubTab == .report {
            reportAndBackupSection
        } else {
            mapSection
        }
    }

    @ViewBuilder
    private var reportAndBackupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Tổng quan danh sách Box", systemImage: "chart.bar.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            HStack(spacing: 8) {
                summaryTile(title: "Tổng", value: "\(store.boxes.count)", color: FBTheme.blue)
                summaryTile(title: "Đã làm", value: "\(store.completedCount)", color: FBTheme.green)
                summaryTile(title: "Có MAC", value: "\(store.macCount)", color: FBTheme.blue)
                summaryTile(title: "Có GPS", value: "\(store.locatedCount)", color: FBTheme.amber)
            }
        }
        .fbCardStyle()

        VStack(alignment: .leading, spacing: 10) {
            Label("Xuất báo cáo Excel (.xlsx)", systemImage: "tablecells.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ExportDateRange.allCases) { r in
                        let active = exportRange == r
                        Button { exportRange = r } label: {
                            Text(r.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(active ? .white : FBTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(active ? FBTheme.green : FBTheme.inputBg)
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            if exportRange == .custom {
                VStack(spacing: 6) {
                    DatePicker("Từ ngày", selection: $exportCustomStart, displayedComponents: .date)
                        .font(.system(size: 12.5, weight: .medium))
                    DatePicker("Đến ngày", selection: $exportCustomEnd, in: exportCustomStart..., displayedComponents: .date)
                        .font(.system(size: 12.5, weight: .medium))
                }
                .padding(9)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            let count = store.boxes(in: exportRange, customStart: exportCustomStart, customEnd: exportCustomEnd).count
            Text("Sẽ xuất \(count) Box (gồm Tên, IP, Địa chỉ MAC, Trạng thái, Ghi chú, Thời gian, Địa chỉ, Tọa độ, Link Google Maps).")
                .font(.system(size: 12))
                .foregroundColor(FBTheme.textSecondary)

            Button { exportExcelCSV() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up.fill")
                    Text("Xuất báo cáo Excel (\(count) Box)")
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(FBTheme.green)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .disabled(count == 0)
            .opacity(count == 0 ? 0.55 : 1)

            Button { exportCombinedExcelXLSX() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.3d.up.fill")
                    Text("Xuất gộp 1 file Excel (3 Sheet: ADB + Lắp đặt + Thống kê)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(FBTheme.blue)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .disabled(store.boxes.isEmpty && store.installations.isEmpty)
            .opacity((store.boxes.isEmpty && store.installations.isEmpty) ? 0.55 : 1)
        }
        .fbCardStyle()

        VStack(alignment: .leading, spacing: 10) {
            Label("Sao lưu & khôi phục khi xóa app", systemImage: "externaldrive.badge.icloud")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            Text("Lưu file .json (gồm danh sách Box, MAC, GPS, trạng thái, ghi chú và cả bộ phím tắt lệnh tùy chỉnh).")
                .font(.system(size: 12))
                .foregroundColor(FBTheme.textSecondary)

            HStack(spacing: 8) {
                Button { exportBackupJSON() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.down.fill")
                        Text("Sao lưu JSON")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(FBTheme.blue)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button { showImporter = true } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Khôi phục")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(FBTheme.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .fbCardStyle()
    }

    @ViewBuilder
    private var mapSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Bản đồ (\(mapPins.count) điểm)", systemImage: "map.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Spacer()
                if !mapPins.isEmpty {
                    Button("Căn giữa") { centerMapOnPins() }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.blue)
                }
            }

            // Tích chọn hiển thị: Bản đồ ADB, Bản đồ Lắp đặt, hoặc cả 2
            HStack(spacing: 8) {
                Button {
                    showADBMapPins.toggle()
                    if !showADBMapPins { selectedPinBox = nil }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: showADBMapPins ? "checkmark.square.fill" : "square")
                            .font(.system(size: 14, weight: .bold))
                        Text("ADB (\(store.locatedCount))")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundColor(showADBMapPins ? FBTheme.blue : FBTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showADBMapPins ? FBTheme.blueSoft : FBTheme.inputBg)
                    .clipShape(Capsule())
                }

                Button {
                    showInstallMapPins.toggle()
                    if !showInstallMapPins { selectedPinInstall = nil }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: showInstallMapPins ? "checkmark.square.fill" : "square")
                            .font(.system(size: 14, weight: .bold))
                        Text("Lắp đặt (\(store.installations.filter(\.hasLocation).count))")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundColor(showInstallMapPins ? FBTheme.amber : FBTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(showInstallMapPins ? Color.orange.opacity(0.14) : FBTheme.inputBg)
                    .clipShape(Capsule())
                }
                Spacer()
            }

            if mapPins.isEmpty {
                Text("Không có điểm nào được chọn hoặc chưa có tọa độ GPS. Khi kết nối ADB hoặc lưu Lắp đặt có GPS, điểm sẽ hiện ở đây.")
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.textSecondary)
                    .padding(.vertical, 18)
            } else {
                Map(coordinateRegion: $mapRegion, annotationItems: mapPins) { pin in
                    MapAnnotation(coordinate: pin.coordinate) {
                        Button {
                            selectedPinBox = pin.adbBox
                            selectedPinInstall = pin.installation
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: pin.installation != nil ? "wrench.and.screwdriver.fill" : "mappin.circle.fill")
                                    .font(.system(size: pin.installation != nil ? 15 : 26))
                                    .foregroundColor(pin.color)
                                    .padding(pin.installation != nil ? 6 : 0)
                                    .background(Circle().fill(Color.white))
                                Text(pin.title)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(FBTheme.textPrimary)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.white.opacity(0.92))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }
                .frame(height: 360)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(FBTheme.border, lineWidth: 1))
            }
        }
        .fbCardStyle()

        if let inst = selectedPinInstall {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(inst.macAddress)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundColor(FBTheme.textPrimary)
                    Spacer()
                    Text(inst.service.rawValue)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(FBTheme.amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.14))
                        .clipShape(Capsule())
                }
                Text(inst.address)
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.blue)
                if let room = inst.room, !room.isEmpty {
                    Text("Phòng: \(room)")
                        .font(.system(size: 12))
                        .foregroundColor(FBTheme.textPrimary)
                }
                if let email = inst.email, !email.isEmpty {
                    Text("Email: \(email)")
                        .font(.system(size: 12))
                        .foregroundColor(FBTheme.textSecondary)
                }
                if let url = inst.mapsURL {
                    Button { UIApplication.shared.open(url) } label: {
                        Label("Chỉ đường Google Maps", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(FBTheme.amber)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.top, 4)
                }
            }
            .fbCardStyle()
        }

        if let box = selectedPinBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(box.displayTitle)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                    Spacer()
                    Text(box.isCompleted ? "Đã làm" : "Chưa làm")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(box.isCompleted ? FBTheme.green : FBTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(box.isCompleted ? FBTheme.greenSoft : FBTheme.inputBg)
                        .clipShape(Capsule())
                }
                Text(box.address)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(FBTheme.textSecondary)
                if let mac = box.macAddress {
                    Text("MAC: \(mac)")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(FBTheme.textPrimary)
                }
                if let addr = box.locationName ?? box.coordinateText {
                    Text(addr)
                        .font(.system(size: 12))
                        .foregroundColor(FBTheme.blue)
                }
                if let note = box.note, !note.isEmpty {
                    Text("Ghi chú: \(note)")
                        .font(.system(size: 12))
                        .foregroundColor(FBTheme.textSecondary)
                }
                if let url = box.mapsURL {
                    Button { UIApplication.shared.open(url) } label: {
                        Label("Chỉ đường Google Maps", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(FBTheme.green)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.top, 4)
                }
            }
            .fbCardStyle()
        }
    }

    // MARK: - Helpers cho Lắp đặt Box & Quét MAC OCR

    private func installations(in bucket: InstallListBucket) -> [BoxInstallation] {
        switch bucket {
        case .retrieved:
            return store.installations.filter { $0.actionType == .retrieve }
        case .international, .japanese, .newhome, .sakura:
            guard let svc = bucket.serviceType else { return [] }
            return store.installations.filter { $0.actionType != .retrieve && $0.service == svc }
        }
    }

    private var filteredInstallations: [BoxInstallation] {
        let base = installations(in: installListBucket)
        let q = installSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter { item in
            item.address.lowercased().contains(q)
                || item.macAddress.lowercased().contains(q)
                || item.service.rawValue.lowercased().contains(q)
                || (item.room?.lowercased().contains(q) ?? false)
                || (item.email?.lowercased().contains(q) ?? false)
        }
    }

    private func handlePickedMACImage(_ image: UIImage) {
        isScanningMAC = true
        Task {
            let detected = await MACScannerService.scanMAC(from: image)
            isScanningMAC = false
            if let detected {
                installMAC = detected
                showNotice("Đã quét thấy MAC", "Địa chỉ MAC đã tự động điền: \(detected)")
            } else {
                showNotice("Không nhận diện được MAC", "Hãy chụp gần hơn, rõ nét phần nhãn chứa mã MAC hoặc nhập tay.")
            }
        }
    }

    private func autoFillInstallAddress(silent: Bool = false) {
        if silent && didManuallyEditInstallAddress && !installAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return
        }
        Task {
            if let loc = await locationService.requestCurrentLocation() {
                if silent && didManuallyEditInstallAddress && !installAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return
                }
                installLat = loc.latitude
                installLon = loc.longitude
                if let addr = loc.address, !addr.isEmpty {
                    installAddress = addr
                } else if !silent {
                    showToast("Chưa lấy được tên đường/ngõ (kiểm tra mạng) — toạ độ vẫn đã lưu ngầm.", style: .warning)
                }
                if !silent {
                    didManuallyEditInstallAddress = false
                    showToast("Đã cập nhật địa chỉ theo GPS mới nhất")
                }
            } else if !silent {
                showNotice("Chưa lấy được GPS", "Hãy bật định vị hoặc nhập địa chỉ thủ công.")
            }
        }
    }

    private func commitInstallation(_ item: BoxInstallation) {
        store.currentActorName = teamSync.effectiveActorName
        store.addInstallation(item)
        if teamSync.isInTeam {
            teamSync.markPendingSync()
            Task { _ = await teamSync.syncNow(store: store, silent: true) }
        }
        installRoom = ""
        installMAC = ""
        installOldMAC = ""
        installEmail = ""
        installNote = ""
        showNotice("Đã lưu \(item.actionType.rawValue)", "MAC \(item.macAddress) (\(item.service.rawValue)) đã lưu vào máy.", style: .success)
    }

    private func saveNewInstallation() {
        let addr = installAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let mac = installMAC.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let oldMac = installOldMAC.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !addr.isEmpty else {
            showNotice("Thiếu địa chỉ", "Hãy nhập địa chỉ hoặc bấm Lấy lại GPS.", style: .error)
            return
        }
        guard !mac.isEmpty else {
            showNotice("Thiếu địa chỉ MAC", "Hãy nhập địa chỉ MAC hoặc chụp/chọn ảnh để tự động quét.", style: .error)
            return
        }
        let item = BoxInstallation(
            actionType: .newInstall,
            address: addr,
            macAddress: mac,
            oldMacAddress: nil,
            service: installService,
            previousService: nil,
            room: installRoom,
            email: installEmail,
            note: installNote,
            latitude: installLat ?? locationService.lastLatitude,
            longitude: installLon ?? locationService.lastLongitude
        )

        if !store.findDuplicateInstallations(for: mac).isEmpty {
            pendingDuplicateInstall = item
            return
        }
        commitInstallation(item)
    }

    private func exportInstallationsExcelCSV() {
        let data = store.exportInstallationsExcelXLSXData(range: installExportRange, customStart: installCustomStart, customEnd: installCustomEnd)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ADB-BOX-LapDat-\(Self.fileDateStamp()).xlsx")
        do {
            try data.write(to: url, options: .atomic)
            shareItem = ShareFileItem(url: url)
            adb.log(.info, "Đã xuất báo cáo lắp đặt .xlsx (\(installExportRange.rawValue)): \(url.lastPathComponent)")
        } catch {
            showNotice("Lỗi xuất báo cáo lắp đặt", error.localizedDescription)
        }
    }

    // MARK: - Tab 4: Lắp đặt Box (OCR MAC + 4 dịch vụ + Excel riêng)

    @ViewBuilder
    private var installTabContent: some View {
        HStack(spacing: 6) {
            ForEach(InstallSubTab.allCases) { sub in
                let active = installSubTab == sub
                let label = sub == .list ? "Danh sách (\(store.installations.count))" : sub.rawValue
                Button {
                    hideKeyboard()
                    withAnimation(.easeOut(duration: 0.15)) {
                        installSubTab = sub
                    }
                    if sub == .list && teamSync.isInTeam && teamSync.isOnline {
                        Task { await teamSync.pullAndMergeSilent(store: store) }
                    }
                } label: {
                    Text(label)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(active ? .white : FBTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(active ? FBTheme.blue : FBTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(active ? FBTheme.blue : FBTheme.border, lineWidth: 1)
                        )
                }
            }
        }

        if installSubTab == .form {
            installFormSection
        } else if installSubTab == .list {
            installListAndExportSection
        } else {
            teamSyncCard
        }
    }

    @ViewBuilder
    private var installFormSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Ghi nhận lắp đặt Box", systemImage: "wrench.and.screwdriver.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            // Địa chỉ (tự lấy GPS hoặc nhập tay)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Địa chỉ lắp đặt")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.textSecondary)
                    Spacer()
                    Button {
                        autoFillInstallAddress(silent: false)
                    } label: {
                        Label("Lấy lại GPS", systemImage: "location.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(FBTheme.blue)
                    }
                }
                TextField("Đang tự lấy GPS… (nhập tay để sửa)", text: $installAddress)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onChange(of: installAddress) { newVal in
                        if newVal != locationService.lastAddress && !newVal.isEmpty {
                            didManuallyEditInstallAddress = true
                        }
                    }
            }

            // Phòng (có thể nhập hoặc để trống)
            VStack(alignment: .leading, spacing: 4) {
                Text("Phòng (tùy chọn — có thể để trống)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.textSecondary)
                TextField("VD: P.201 hoặc để trống", text: $installRoom)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            // Địa chỉ MAC (nhập tay hoặc chụp/chọn ảnh tự scan OCR)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Địa chỉ MAC")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(FBTheme.textSecondary)
                    Spacer()
                    Button {
                        showCameraPicker = true
                    } label: {
                        Label("Chụp quét", systemImage: "camera.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(FBTheme.blue)
                    }
                    Button {
                        showPhotoPicker = true
                    } label: {
                        Label("Chọn ảnh", systemImage: "photo.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(FBTheme.green)
                    }
                }
                HStack {
                    TextField("VD: AA:BB:CC:DD:EE:FF", text: $installMAC)
                        .font(.system(size: 13, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                    if isScanningMAC {
                        ProgressView().scaleEffect(0.8)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                let dups = store.findDuplicateInstallations(for: installMAC)
                if !dups.isEmpty {
                    let first = dups[0]
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(FBTheme.amber)
                            .font(.system(size: 13))
                        Text("Cảnh báo trùng MAC: đã ghi nhận \(dups.count) lần (gần nhất: \(first.actionType.rawValue) · \(first.service.rawValue) · \(first.address)).")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(FBTheme.textPrimary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FBTheme.amber.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }

            // Dịch vụ chạy (4 dịch vụ)
            VStack(alignment: .leading, spacing: 6) {
                Text("Dịch vụ chạy")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.textSecondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(BoxServiceType.allCases) { svc in
                        let active = installService == svc
                        Button {
                            installService = svc
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: active ? "checkmark.circle.fill" : "tv")
                                    .font(.system(size: 12, weight: .bold))
                                Text(svc.rawValue)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                            .foregroundColor(active ? .white : FBTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 6)
                            .background(
                                active
                                ? AnyShapeStyle(LinearGradient(colors: [FBTheme.blue, Color(red: 0.051, green: 0.373, blue: 0.820)], startPoint: .leading, endPoint: .trailing))
                                : AnyShapeStyle(FBTheme.inputBg)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(active ? Color.clear : FBTheme.border, lineWidth: 0.9)
                            )
                        }
                    }
                }
            }

            // Email (tùy chọn)
            VStack(alignment: .leading, spacing: 4) {
                Text("Email liên hệ (tùy chọn)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(FBTheme.textSecondary)
                TextField("VD: khachhang@gmail.com", text: $installEmail)
                    .font(.system(size: 13))
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            // Ghi chú thêm
            TextField("Ghi chú thêm (tùy chọn)", text: $installNote)
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(["Khách hẹn lắp lại", "Dây HDMI lỗi", "Nguồn yếu", "Mạng chập chờn"], id: \.self) { tag in
                        Button {
                            if installNote.isEmpty {
                                installNote = tag
                            } else if !installNote.contains(tag) {
                                installNote += ", \(tag)"
                            }
                        } label: {
                            Text(tag)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(FBTheme.blue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(FBTheme.blueSoft)
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            Button {
                saveNewInstallation()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                    Text("Lưu bản ghi lắp đặt")
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(FBTheme.green)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .fbCardStyle()
        .onAppear {
            if installAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let cached = locationService.lastAddress, !cached.isEmpty {
                    installAddress = cached
                    installLat = locationService.lastLatitude
                    installLon = locationService.lastLongitude
                }
            }
            autoFillInstallAddress(silent: true)
        }
    }

    @ViewBuilder
    private var installListAndExportSection: some View {
        // Xuất báo cáo Excel lắp đặt RIÊNG BIỆT với báo cáo ADB
        VStack(alignment: .leading, spacing: 10) {
            Label("Xuất báo cáo Lắp đặt (.xlsx)", systemImage: "doc.richtext.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ExportDateRange.allCases) { r in
                        let active = installExportRange == r
                        Button { installExportRange = r } label: {
                            Text(r.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(active ? .white : FBTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(active ? FBTheme.green : FBTheme.inputBg)
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            if installExportRange == .custom {
                VStack(spacing: 6) {
                    DatePicker("Từ ngày", selection: $installCustomStart, displayedComponents: .date)
                        .font(.system(size: 12.5, weight: .medium))
                    DatePicker("Đến ngày", selection: $installCustomEnd, in: installCustomStart..., displayedComponents: .date)
                        .font(.system(size: 12.5, weight: .medium))
                }
                .padding(9)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            let count = store.installations(in: installExportRange, customStart: installCustomStart, customEnd: installCustomEnd).count
            Button {
                exportInstallationsExcelCSV()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up.fill")
                    Text("Xuất báo cáo Lắp đặt (\(count) bản ghi)")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(FBTheme.blue)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .disabled(count == 0)
            .opacity(count == 0 ? 0.55 : 1)
        }
        .fbCardStyle()

        // Danh sách lắp đặt đã lưu
        if store.installations.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tray")
                    .font(.system(size: 26))
                    .foregroundColor(FBTheme.textSecondary)
                Text("Chưa có bản ghi lắp đặt nào. Chuyển sang mục Nhập mới để thêm.")
                    .font(.system(size: 12))
                    .foregroundColor(FBTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .fbCardStyle()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Danh sách Box (\(store.installations.count))")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(FBTheme.textPrimary)
                        Text("Chạm vào 1 box để đổi mới, chuyển dịch vụ, thu hồi hoặc sửa.")
                            .font(.system(size: 11))
                            .foregroundColor(FBTheme.textSecondary)
                    }
                    Spacer()
                    Button {
                        showInstallHistorySheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.arrow.circlepath")
                            Text("Nhật ký (\(store.installationHistory.count))")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(FBTheme.blue)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(FBTheme.blueSoft)
                        .clipShape(Capsule())
                    }
                }

                // 5 danh sách tách riêng: 4 dịch vụ hoạt động + Đã thu hồi
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(InstallListBucket.allCases) { bucket in
                            let active = installListBucket == bucket
                            let cnt = installations(in: bucket).count
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    installListBucket = bucket
                                }
                            } label: {
                                Text("\(bucket.rawValue) (\(cnt))")
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(active ? .white : (bucket == .retrieved ? FBTheme.red : FBTheme.textSecondary))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(active ? bucket.accentColor : (bucket == .retrieved ? FBTheme.redSoft : FBTheme.inputBg))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundColor(FBTheme.textSecondary)
                    TextField("Tìm địa chỉ, MAC, phòng, dịch vụ, email…", text: $installSearch)
                        .font(.system(size: 12))
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                if filteredInstallations.isEmpty {
                    Text(installListBucket == .retrieved ? "Chưa có box nào trong danh sách Đã thu hồi." : "Chưa có box nào đang chạy dịch vụ \(installListBucket.rawValue).")
                        .font(.system(size: 12))
                        .foregroundColor(FBTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 14)
                }

                ForEach(filteredInstallations) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.macAddress)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(FBTheme.textPrimary)
                            Spacer()
                            let badgeColor: Color = item.actionType == .newInstall ? FBTheme.green : (item.actionType == .retrieve ? FBTheme.red : FBTheme.amber)
                            Text(item.actionType.rawValue)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(badgeColor)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(badgeColor.opacity(0.14))
                                .clipShape(Capsule())
                            Text(item.service.rawValue)
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(FBTheme.blue)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(FBTheme.blueSoft)
                                .clipShape(Capsule())
                        }
                        if item.actionType == .replaceFaulty, let old = item.oldMacAddress, !old.isEmpty {
                            Text("Thay từ MAC lỗi: \(old)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundColor(FBTheme.red)
                        } else if item.actionType == .switchService, let prev = item.previousService {
                            Text("Chuyển từ: \(prev.rawValue) → \(item.service.rawValue)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(FBTheme.amber)
                        }
                        Text(item.address)
                            .font(.system(size: 12))
                            .foregroundColor(FBTheme.textPrimary)
                        HStack(spacing: 10) {
                            if let room = item.room, !room.isEmpty {
                                Text("Phòng: \(room)")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(FBTheme.textSecondary)
                            }
                            if let email = item.email, !email.isEmpty {
                                Text(email)
                                    .font(.system(size: 11))
                                    .foregroundColor(FBTheme.blue)
                                    .lineLimit(1)
                            }
                            Spacer()
                            HStack(spacing: 4) {
                                Image(systemName: "slider.horizontal.3")
                                Text("Sửa")
                            }
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(FBTheme.blue)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(FBTheme.blueSoft)
                            .clipShape(Capsule())
                            Button { store.removeInstallation(item) } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12))
                                    .foregroundColor(FBTheme.red)
                            }
                        }
                        if let note = item.note, !note.isEmpty {
                            Text("Ghi chú: \(note)")
                                .font(.system(size: 11))
                                .foregroundColor(FBTheme.textSecondary)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FBTheme.inputBg.opacity(0.6))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedInstallForAction = item
                    }
                }
            }
            .fbCardStyle()
        }
    }

    // MARK: - Liquid Glass Action Sheet (Mẫu 2) & Edit Modal (Mẫu 1)

    @ViewBuilder
    private func installActionSheetOverlay(item: BoxInstallation) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(isDarkMode ? 0.55 : 0.34)
                .ignoresSafeArea()
                .onTapGesture {
                    selectedInstallForAction = nil
                }

            VStack(spacing: 12) {
                Capsule()
                    .fill(FBTheme.textSecondary.opacity(0.45))
                    .frame(width: 40, height: 4)
                    .padding(.top, 2)

                VStack(spacing: 3) {
                    Text("Thiết bị: \(item.macAddress)")
                        .font(.system(size: 15.5, weight: .bold, design: .monospaced))
                        .foregroundColor(FBTheme.textPrimary)
                    Text("\(item.service.rawValue) • \(item.address)\(item.room.map { " • Phòng \($0)" } ?? "")")
                        .font(.system(size: 12))
                        .foregroundColor(FBTheme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 6)

                VStack(spacing: 8) {
                    if item.actionType == .retrieve {
                        HStack(spacing: 8) {
                            Image(systemName: "lock.fill")
                                .foregroundColor(FBTheme.red)
                            Text("Box đã thu hồi — không thể chuyển đổi dịch vụ hoặc thay thế.")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(FBTheme.red)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FBTheme.red.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 11))

                        actionSheetRow(
                            title: "Chỉnh sửa thông tin",
                            subtitle: "Cập nhật ghi chú, địa chỉ hoặc liên hệ",
                            icon: "pencil.circle.fill",
                            color: FBTheme.green
                        ) {
                            openInstallEditor(item, mode: .editInfo)
                        }
                    } else {
                        actionSheetRow(
                            title: "Thay thế box lỗi (đổi MAC)",
                            subtitle: "Đổi sang MAC mới, tự lưu lại MAC cũ",
                            icon: "arrow.left.arrow.right.circle.fill",
                            color: FBTheme.amber
                        ) {
                            openInstallEditor(item, mode: .replaceFaulty)
                        }

                        actionSheetRow(
                            title: "Chuyển đổi dịch vụ",
                            subtitle: "Chọn dịch vụ mới, lưu lịch sử dịch vụ cũ",
                            icon: "arrow.triangle.2.circlepath.circle.fill",
                            color: FBTheme.blue
                        ) {
                            openInstallEditor(item, mode: .switchService)
                        }

                        actionSheetRow(
                            title: "Chỉnh sửa thông tin",
                            subtitle: "Sửa địa chỉ, phòng, MAC, dịch vụ, email, ghi chú",
                            icon: "pencil.circle.fill",
                            color: FBTheme.green
                        ) {
                            openInstallEditor(item, mode: .editInfo)
                        }

                        actionSheetRow(
                            title: "Thu hồi box",
                            subtitle: "Chuyển sang danh sách Đã thu hồi",
                            icon: "tray.and.arrow.up.fill",
                            color: FBTheme.red
                        ) {
                            openInstallEditor(item, mode: .retrieve)
                        }
                    }
                }

                Button {
                    selectedInstallForAction = nil
                } label: {
                    Text("Hủy")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(FBTheme.inputBg)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(FBTheme.border, lineWidth: 0.9)
                        )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .background(.ultraThinMaterial)
            .background(FBTheme.card.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(FBTheme.border, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(isDarkMode ? 0.45 : 0.16), radius: 22, x: 0, y: -4)
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
        }
    }

    private func actionSheetRow(
        title: String,
        subtitle: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(color)
                    .frame(width: 38, height: 38)
                    .background(color.opacity(0.15))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(color)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(FBTheme.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(FBTheme.textSecondary.opacity(0.7))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(FBTheme.inputBg.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(color.opacity(0.22), lineWidth: 0.9)
            )
        }
    }

    private func showEditBanner(_ message: String, style: ToastStyle = .info) {
        editBannerTask?.cancel()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            editBanner = ToastBanner(message: message, style: style)
        }
        editBannerTask = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled {
                await MainActor.run {
                    withAnimation(.easeOut(duration: 0.2)) {
                        editBanner = nil
                    }
                }
            }
        }
    }

    private func showEditAlertDialog(_ title: String, _ message: String) {
        editAlertTitle = title
        editAlertMessage = message
        showEditAlert = true
    }

    private func handleEditPickedMACImage(_ image: UIImage) {
        editIsScanningMAC = true
        showEditBanner("Đang nhận diện mã MAC từ ảnh…", style: .info)
        Task {
            let detected = await MACScannerService.scanMAC(from: image)
            editIsScanningMAC = false
            if let detected {
                editNewMAC = detected
                showEditBanner("Đã quét thấy MAC: \(detected)", style: .success)
            } else {
                showEditBanner("Không nhận diện được MAC — hãy chụp rõ nhãn hơn hoặc nhập tay.", style: .error)
                showEditAlertDialog("Không nhận diện được MAC", "Hãy chụp gần hơn, rõ nét phần nhãn chứa mã MAC hoặc nhập tay.")
            }
        }
    }

    private func fetchMACForEditFromADB() {
        guard isConnected else {
            showEditBanner("Chưa kết nối ADB với Android Box.", style: .warning)
            return
        }
        editIsFetchingADB = true
        Task {
            let fetched = await adb.fetchMACAddress()
            editIsFetchingADB = false
            if let mac = fetched, !mac.isEmpty {
                editNewMAC = mac.uppercased()
                showEditBanner("Đã lấy MAC từ Box: \(mac.uppercased())", style: .success)
            } else {
                showEditBanner("Không đọc được MAC từ Box đang kết nối.", style: .error)
            }
        }
    }

    private func openInstallEditor(_ item: BoxInstallation, mode: InstallEditMode) {
        selectedInstallForAction = nil
        editingInstallTarget = item
        editBanner = nil
        editNewMAC = mode == .replaceFaulty ? "" : item.macAddress
        editService = item.service
        editAddress = item.address
        editRoom = item.room ?? ""
        editEmail = item.email ?? ""
        editNote = mode == .retrieve ? "" : (item.note ?? "")
        editingInstallMode = mode
    }

    private func commitInstallEdit(target: BoxInstallation, mode: InstallEditMode) {
        var updated = target
        let trimmedNote = editNote.trimmingCharacters(in: .whitespacesAndNewlines)

        switch mode {
        case .replaceFaulty:
            let newMAC = editNewMAC.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !newMAC.isEmpty else {
                showEditBanner("Vui lòng nhập hoặc quét địa chỉ MAC mới.", style: .warning)
                showEditAlertDialog("Thiếu địa chỉ MAC mới", "Hãy nhập tay, quét Camera OCR, chọn ảnh hoặc lấy từ ADB trước khi lưu.")
                return
            }
            if newMAC == target.macAddress.uppercased() {
                showEditBanner("MAC mới đang trùng với MAC cũ.", style: .warning)
                showEditAlertDialog("MAC chưa thay đổi", "Vui lòng nhập địa chỉ MAC khác với MAC hiện tại (\(target.macAddress)).")
                return
            }
            updated.actionType = .replaceFaulty
            updated.oldMacAddress = target.macAddress
            updated.macAddress = newMAC
            updated.note = trimmedNote.isEmpty ? nil : trimmedNote
            updated.installedAt = .now

        case .switchService:
            guard target.actionType != .retrieve else {
                showEditBanner("Box đã thu hồi không thể chuyển dịch vụ.", style: .error)
                showEditAlertDialog("Không thể chuyển dịch vụ", "Box này đã ở trạng thái Đã thu hồi.")
                return
            }
            guard editService != target.service else {
                showEditBanner("Vui lòng chọn dịch vụ mới khác dịch vụ hiện tại.", style: .warning)
                showEditAlertDialog("Chưa chọn dịch vụ mới", "Hãy chọn 1 dịch vụ khác \(target.service.rawValue) để chuyển đổi.")
                return
            }
            updated.actionType = .switchService
            updated.previousService = target.service
            updated.service = editService
            updated.note = trimmedNote.isEmpty ? nil : trimmedNote
            updated.installedAt = .now

        case .retrieve:
            updated.actionType = .retrieve
            updated.note = trimmedNote.isEmpty ? nil : trimmedNote
            updated.installedAt = .now

        case .editInfo:
            let cleanAddr = editAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanMAC = editNewMAC.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !cleanAddr.isEmpty, !cleanMAC.isEmpty else {
                showEditBanner("Địa chỉ lắp đặt và MAC không được để trống.", style: .warning)
                showEditAlertDialog("Thiếu thông tin bắt buộc", "Vui lòng nhập đầy đủ Địa chỉ lắp đặt và Địa chỉ MAC.")
                return
            }
            updated.address = cleanAddr
            updated.macAddress = cleanMAC
            updated.service = editService
            let r = editRoom.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.room = r.isEmpty ? nil : r
            let e = editEmail.trimmingCharacters(in: .whitespacesAndNewlines)
            updated.email = e.isEmpty ? nil : e
            updated.note = trimmedNote.isEmpty ? nil : trimmedNote
        }

        store.currentActorName = teamSync.effectiveActorName
        store.updateInstallation(updated)
        if teamSync.isInTeam {
            teamSync.markPendingSync()
            Task { _ = await teamSync.syncNow(store: store, silent: true) }
        }
        if updated.actionType == .retrieve {
            installListBucket = .retrieved
        } else if let targetBucket = InstallListBucket.allCases.first(where: { $0.serviceType == updated.service }) {
            installListBucket = targetBucket
        }
        editingInstallMode = nil
        editingInstallTarget = nil
        showNotice(
            "Đã cập nhật: \(mode.shortTitle)",
            "Box \(updated.macAddress) • \(updated.service.rawValue) đã được lưu và làm mới trong danh sách.",
            style: .success
        )
    }

    @ViewBuilder
    private func installEditSheet(target: BoxInstallation, mode: InstallEditMode) -> some View {
        let trimmedMAC = editNewMAC.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let otherDuplicates = (!trimmedMAC.isEmpty && (mode == .replaceFaulty || mode == .editInfo))
            ? store.findDuplicateInstallations(for: trimmedMAC).filter { $0.id != target.id }
            : []

        ZStack(alignment: .top) {
            LinearGradient(
                colors: [FBTheme.canvas, FBTheme.canvasAccent, FBTheme.canvas],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // Header giống chuẩn Liquid Glass
                HStack(spacing: 10) {
                    Text(mode.shortTitle)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                    Spacer()
                    Button {
                        editingInstallMode = nil
                        editingInstallTarget = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(FBTheme.textSecondary)
                            .frame(width: 30, height: 30)
                            .background(FBTheme.inputBg)
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        // Thẻ tóm tắt box hiện tại (Mẫu 1)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Thông tin box hiện tại")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(FBTheme.textPrimary)
                            Label {
                                Text("MAC cũ: \(target.macAddress)")
                                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(FBTheme.textPrimary)
                            } icon: {
                                Image(systemName: "cpu")
                                    .font(.system(size: 12))
                                    .foregroundColor(FBTheme.blue)
                            }
                            Label {
                                Text("Dịch vụ: \(target.service.rawValue)")
                                    .font(.system(size: 12))
                                    .foregroundColor(FBTheme.textSecondary)
                            } icon: {
                                Image(systemName: "tv")
                                    .font(.system(size: 12))
                                    .foregroundColor(FBTheme.green)
                            }
                            Label {
                                Text("Địa chỉ: \(target.address)\(target.room.map { " • Phòng \($0)" } ?? "")")
                                    .font(.system(size: 12))
                                    .foregroundColor(FBTheme.textSecondary)
                            } icon: {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 12))
                                    .foregroundColor(FBTheme.amber)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(FBTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(FBTheme.border, lineWidth: 1)
                        )

                        // Khu vực nhập liệu theo từng chức năng — font/spacing giống hệt Lắp đặt
                        switch mode {
                        case .replaceFaulty:
                            editMACFieldBlock(label: "Địa chỉ MAC mới", duplicates: otherDuplicates)
                            editNoteFieldBlock(label: "Lý do thay thế / Ghi chú", placeholder: "VD: Box hỏng nguồn, không lên hình…")

                        case .switchService:
                            editServiceGridBlock(label: "Chọn dịch vụ mới")
                            editNoteFieldBlock(label: "Ghi chú chuyển đổi (tùy chọn)", placeholder: "Nhập ghi chú chuyển dịch vụ…")
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(FBTheme.amber)
                                Text("Dịch vụ cũ (\(target.service.rawValue)) sẽ được tự động lưu vào lịch sử bản ghi.")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(FBTheme.amber)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FBTheme.amber.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                        case .retrieve:
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.octagon.fill")
                                    .foregroundColor(FBTheme.red)
                                Text("Trạng thái của box \(target.macAddress) sẽ được cập nhật thành Thu hồi box trong danh sách và báo cáo.")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(FBTheme.red)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(FBTheme.red.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            editNoteFieldBlock(label: "Lý do thu hồi / tình trạng box", placeholder: "VD: Khách trả dịch vụ, box còn nguyên…")

                        case .editInfo:
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Địa chỉ lắp đặt")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(FBTheme.textPrimary)
                                TextField("Nhập địa chỉ lắp đặt", text: $editAddress)
                                    .font(.system(size: 13))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 9)
                                    .background(FBTheme.inputBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Phòng (tùy chọn)")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(FBTheme.textPrimary)
                                TextField("VD: P.201", text: $editRoom)
                                    .font(.system(size: 13))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 9)
                                    .background(FBTheme.inputBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                            editMACFieldBlock(label: "Địa chỉ MAC", duplicates: otherDuplicates)
                            editServiceGridBlock(label: "Dịch vụ chạy")
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Email (tùy chọn)")
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundColor(FBTheme.textPrimary)
                                TextField("Email liên hệ", text: $editEmail)
                                    .font(.system(size: 13))
                                    .keyboardType(.emailAddress)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 9)
                                    .background(FBTheme.inputBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                            editNoteFieldBlock(label: "Ghi chú thêm (tùy chọn)", placeholder: "Nhập ghi chú…")
                        }

                        // Nút Lưu / Hủy đồng bộ Liquid Glass
                        VStack(spacing: 8) {
                            Button {
                                commitInstallEdit(target: target, mode: mode)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: mode == .retrieve ? "tray.and.arrow.up.fill" : "checkmark.circle.fill")
                                    Text(mode == .retrieve ? "Xác nhận thu hồi box" : "Lưu thay đổi")
                                }
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(
                                    mode == .retrieve
                                    ? AnyShapeStyle(FBTheme.red)
                                    : AnyShapeStyle(LinearGradient(colors: [FBTheme.blue, Color(red: 0.051, green: 0.373, blue: 0.820)], startPoint: .leading, endPoint: .trailing))
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }

                            Button {
                                editingInstallMode = nil
                                editingInstallTarget = nil
                            } label: {
                                Text("Hủy")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(FBTheme.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(FBTheme.inputBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            }
                        }
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .scrollDismissesKeyboard(.interactively)
            }

            // Toast thông báo nổi NGAY TRÊN ĐẦU SHEET (không bao giờ bị che!)
            if let banner = editBanner {
                toastBannerView(banner)
                    .padding(.top, 10)
                    .padding(.horizontal, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
            }
        }
        .preferredColorScheme(isDarkMode ? .dark : .light)
        .sheet(isPresented: $showEditCameraPicker) {
            LiveMACScannerSheet { detected in
                editNewMAC = detected
                showEditBanner("Đã quét thấy MAC: \(detected)", style: .success)
            }
        }
        .sheet(isPresented: $showEditPhotoPicker) {
            ImagePickerSheet(sourceType: .photoLibrary) { image in
                handleEditPickedMACImage(image)
            }
        }
        .alert(editAlertTitle, isPresented: $showEditAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(editAlertMessage)
        }
    }

    @ViewBuilder
    private func editMACFieldBlock(label: String, duplicates: [BoxInstallation]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            HStack(spacing: 6) {
                TextField("AA:BB:CC:DD:EE:FF", text: $editNewMAC)
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                if !editNewMAC.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Image(systemName: duplicates.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(duplicates.isEmpty ? FBTheme.green : FBTheme.amber)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .background(FBTheme.inputBg)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(duplicates.isEmpty ? FBTheme.border : FBTheme.amber, lineWidth: 1)
            )

            // 3 nút thao tác giống hệt lúc Lắp đặt
            HStack(spacing: 6) {
                Button { showEditCameraPicker = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "camera.fill")
                        Text("Quét Camera")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(FBTheme.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(editIsScanningMAC)

                Button { showEditPhotoPicker = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "photo.fill")
                        Text("Chọn ảnh OCR")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(FBTheme.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(FBTheme.blueSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(editIsScanningMAC)

                Button { fetchMACForEditFromADB() } label: {
                    HStack(spacing: 4) {
                        if editIsFetchingADB {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Image(systemName: "terminal.fill")
                        }
                        Text("Lấy từ ADB")
                    }
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(isConnected ? FBTheme.green : FBTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(isConnected ? FBTheme.greenSoft : FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(editIsFetchingADB)
            }

            if !duplicates.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(FBTheme.amber)
                    Text("Cảnh báo: MAC này đang trùng với \(duplicates.count) bản ghi khác trong danh sách.")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(FBTheme.amber)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FBTheme.amber.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    @ViewBuilder
    private func editServiceGridBlock(label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(BoxServiceType.allCases) { svc in
                    let active = editService == svc
                    Button { editService = svc } label: {
                        HStack(spacing: 5) {
                            Image(systemName: active ? "checkmark.circle.fill" : "tv")
                                .font(.system(size: 12, weight: .bold))
                            Text(svc.rawValue)
                                .font(.system(size: 11.5, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .foregroundColor(active ? .white : FBTheme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 6)
                        .background(
                            active
                            ? AnyShapeStyle(LinearGradient(colors: [FBTheme.blue, Color(red: 0.051, green: 0.373, blue: 0.820)], startPoint: .leading, endPoint: .trailing))
                            : AnyShapeStyle(FBTheme.inputBg)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(active ? Color.clear : FBTheme.border, lineWidth: 0.9)
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func editNoteFieldBlock(label: String, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12.5, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)
            TextField(placeholder, text: $editNote)
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(FBTheme.inputBg)
                .clipShape(RoundedRectangle(cornerRadius: 9))
        }
    }

    // MARK: - Nhật ký thay đổi Box (không bị xoá, xuất kèm Excel)

    @ViewBuilder
    private var installHistorySheet: some View {
        ZStack {
            LinearGradient(
                colors: [FBTheme.canvas, FBTheme.canvasAccent, FBTheme.canvas],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nhật ký thay đổi Box")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(FBTheme.textPrimary)
                        Text("Lưu vĩnh viễn • tự động xuất kèm sheet NhatKy ThayDoi")
                            .font(.system(size: 11.5))
                            .foregroundColor(FBTheme.textSecondary)
                    }
                    Spacer()
                    Button { showInstallHistorySheet = false } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(FBTheme.textSecondary)
                            .frame(width: 30, height: 30)
                            .background(FBTheme.inputBg)
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 10)

                if store.installationHistory.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "clock.badge.questionmark")
                            .font(.system(size: 28))
                            .foregroundColor(FBTheme.textSecondary)
                        Text("Chưa có lịch sử thay đổi nào.")
                            .font(.system(size: 13))
                            .foregroundColor(FBTheme.textSecondary)
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(store.installationHistory) { entry in
                                let badgeColor: Color = entry.actionType == .newInstall ? FBTheme.green : (entry.actionType == .retrieve ? FBTheme.red : FBTheme.amber)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(entry.actionType.rawValue)
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(badgeColor)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(badgeColor.opacity(0.14))
                                            .clipShape(Capsule())
                                        Text(entry.macAddress)
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .foregroundColor(FBTheme.textPrimary)
                                        Spacer()
                                        Text(entry.timestamp, style: .date)
                                            .font(.system(size: 10.5))
                                            .foregroundColor(FBTheme.textSecondary)
                                    }
                                    Text(entry.summary)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(FBTheme.textPrimary)
                                    Text("\(entry.address)\(entry.room.map { " • Phòng \($0)" } ?? "")")
                                        .font(.system(size: 11))
                                        .foregroundColor(FBTheme.textSecondary)
                                    if let by = entry.updatedBy, !by.isEmpty {
                                        Text("Người thao tác: \(by)")
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundColor(FBTheme.blue)
                                    }
                                    if let note = entry.note, !note.isEmpty {
                                        Text("Ghi chú: \(note)")
                                            .font(.system(size: 11))
                                            .foregroundColor(FBTheme.textSecondary)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(FBTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 11))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11)
                                        .stroke(FBTheme.border, lineWidth: 0.9)
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .preferredColorScheme(isDarkMode ? .dark : .light)
    }

    // MARK: - Tab con Nhóm trong Lắp đặt (mã 6 chữ số, tạo nhiều nhóm, khoá khi đã vào 1 nhóm)

    @ViewBuilder
    private var teamSyncCard: some View {
        // Nhóm đang hoạt động (nếu đã vào / đang mở)
        if teamSync.isInTeam {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(FBTheme.green)
                    Text("Nhóm hiện tại: \(teamSync.teamName)")
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                        .lineLimit(1)
                    Spacer()
                    Text(teamSync.isOwner ? "Trưởng nhóm" : "Thành viên")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(teamSync.isOwner ? FBTheme.amber : FBTheme.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background((teamSync.isOwner ? FBTheme.amber : FBTheme.blue).opacity(0.14))
                        .clipShape(Capsule())
                }

                HStack(spacing: 8) {
                    Text("Mã nhóm (6 số): \(teamSync.teamCode)")
                        .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                        .foregroundColor(FBTheme.blue)
                    Button {
                        UIPasteboard.general.string = teamSync.teamCode
                        showToast("Đã copy mã nhóm: \(teamSync.teamCode)", style: .success)
                    } label: {
                        Image(systemName: "doc.on.doc.fill")
                            .font(.system(size: 12))
                            .foregroundColor(FBTheme.blue)
                    }
                    Spacer()
                    Circle()
                        .fill(teamSync.isOnline ? FBTheme.green : FBTheme.amber)
                        .frame(width: 7, height: 7)
                    Text(teamSync.isOnline ? "Online" : "Offline")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(teamSync.isOnline ? FBTheme.green : FBTheme.amber)
                }
                .padding(9)
                .background(FBTheme.blueSoft)
                .clipShape(RoundedRectangle(cornerRadius: 9))

                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundColor(FBTheme.amber)
                    Text("Bạn đang ở trong 1 nhóm nên tạm khoá vào nhóm khác. Hãy Rời nhóm nếu muốn đổi sang nhóm khác.")
                        .font(.system(size: 11))
                        .foregroundColor(FBTheme.textSecondary)
                }

                Text(teamSync.hasPendingSync ? "Có thay đổi chưa đẩy — sẽ tự đồng bộ khi có mạng." : teamSync.lastSyncText)
                    .font(.system(size: 11))
                    .foregroundColor(FBTheme.textSecondary)

                HStack(spacing: 8) {
                    Button {
                        Task {
                            let (ok, msg) = await teamSync.syncNow(store: store, silent: false)
                            showToast(msg, style: ok ? .success : .warning)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            if teamSync.isSyncing {
                                ProgressView().tint(.white).scaleEffect(0.75)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                            Text(teamSync.isSyncing ? "Đang đồng bộ…" : "Đồng bộ ngay")
                        }
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(FBTheme.blue)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .disabled(teamSync.isSyncing)

                    if teamSync.isOwner {
                        Button {
                            Task {
                                let (ok, msg) = await teamSync.rotateTeamCode(store: store)
                                showToast(msg, style: ok ? .success : .error)
                            }
                        } label: {
                            Text("Đổi mã")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(FBTheme.amber)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 9)
                                .background(FBTheme.amber.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                    }

                    Button {
                        teamSync.leaveTeam()
                        showToast("Đã rời nhóm (dữ liệu trên máy vẫn giữ nguyên)", style: .info)
                    } label: {
                        Text("Rời nhóm")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(FBTheme.red)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(FBTheme.redSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                }
            }
            .fbCardStyle()

            // Danh sách thành viên nhóm (Trưởng nhóm có quyền kích thành viên khác)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundColor(FBTheme.blue)
                    Text("Thành viên nhóm (\(teamSync.members.count))")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                    Spacer()
                }

                if teamSync.members.isEmpty {
                    Text("Chưa tải được danh sách thành viên — bấm Đồng bộ ngay để cập nhật.")
                        .font(.system(size: 11.5))
                        .foregroundColor(FBTheme.textSecondary)
                } else {
                    ForEach(teamSync.members) { member in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(member.displayName + (member.uid == teamSync.uid ? " (Bạn)" : ""))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(FBTheme.textPrimary)
                                Text("\(member.isOwner ? "Trưởng nhóm" : "Thành viên") • \(teamSync.formatLastActive(member.lastActiveAt))")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(member.isOwner ? FBTheme.amber : FBTheme.blue)
                            }
                            Spacer()
                            if teamSync.isOwner && !member.isOwner && member.uid != teamSync.uid {
                                HStack(spacing: 6) {
                                    Button {
                                        Task {
                                            let (ok, msg) = await teamSync.transferOwnership(to: member, store: store)
                                            showToast(msg, style: ok ? .success : .error)
                                        }
                                    } label: {
                                        Text("Trao quyền")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(FBTheme.blue)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(FBTheme.blueSoft)
                                            .clipShape(Capsule())
                                    }
                                    Button {
                                        Task {
                                            let (ok, msg) = await teamSync.kickMember(member, store: store)
                                            showToast(msg, style: ok ? .success : .error)
                                        }
                                    } label: {
                                        Text("Kích")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(FBTheme.red)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(FBTheme.redSoft)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .fbCardStyle()
        } else {
            // Vào nhóm bằng mã 6 chữ số (chỉ hiện khi chưa ở nhóm nào)
            VStack(alignment: .leading, spacing: 8) {
                Label("Vào nhóm bằng mã 6 chữ số", systemImage: "person.badge.plus")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)

                Text("Nhập mã mời 6 số do Trưởng nhóm gửi để xem và cập nhật chung 5 danh sách Box & Nhật ký thay đổi.")
                    .font(.system(size: 11.5))
                    .foregroundColor(FBTheme.textSecondary)

                HStack(spacing: 8) {
                    TextField("VD: 482915", text: $teamCodeInput)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .keyboardType(.numberPad)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .background(FBTheme.inputBg)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    Button {
                        Task {
                            let (ok, msg) = await teamSync.joinTeam(code: teamCodeInput, store: store)
                            if ok { teamCodeInput = "" }
                            showNotice(ok ? "Đã vào nhóm" : "Không vào được nhóm", msg, style: ok ? .success : .error)
                        }
                    } label: {
                        Text("Vào nhóm")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(FBTheme.blue)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .disabled(teamSync.isSyncing)
                }
            }
            .fbCardStyle()
        }

        // Tạo nhóm mới (luôn cho phép tạo nhiều nhóm!)
        VStack(alignment: .leading, spacing: 8) {
            Label("Tạo nhóm mới (mã 6 chữ số)", systemImage: "plus.circle.fill")
                .font(.system(size: 14.5, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            Text("Bạn có thể tạo nhiều nhóm riêng biệt cho từng dự án hoặc khu vực. Dữ liệu mỗi nhóm được lưu riêng trên Firebase (dạng bảng boxes & history dễ xem).")
                .font(.system(size: 11.5))
                .foregroundColor(FBTheme.textSecondary)

            HStack(spacing: 8) {
                TextField("Tên nhóm (VD: Đội Hà Nội 1)", text: $teamNameInput)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                Button {
                    Task {
                        let (ok, msg) = await teamSync.createTeam(name: teamNameInput, store: store)
                        if ok { teamNameInput = "" }
                        showNotice(ok ? "Đã tạo nhóm mới" : "Chưa tạo được nhóm", msg, style: ok ? .success : .error)
                    }
                } label: {
                    Text("Tạo nhóm")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(FBTheme.green)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .disabled(teamSync.isSyncing)
            }
        }
        .fbCardStyle()

        // Danh sách các nhóm đã tạo trên máy này (nếu có)
        if !teamSync.ownedTeams.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Các nhóm bạn đã tạo (\(teamSync.ownedTeams.count))", systemImage: "folder.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)

                ForEach(teamSync.ownedTeams) { info in
                    let active = info.code == teamSync.teamCode
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.name)
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(FBTheme.textPrimary)
                            Text("Mã: \(info.code) • PIN quản trị: \(info.adminPin)")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundColor(FBTheme.textSecondary)
                        }
                        Spacer()
                        Button {
                            Task {
                                let (ok, msg) = await teamSync.switchToOwnedTeam(info, store: store)
                                showToast(msg, style: ok ? .success : .warning)
                            }
                        } label: {
                            Text(active ? "Đang mở" : "Mở nhóm")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(active ? FBTheme.green : FBTheme.blue)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(9)
                    .background(FBTheme.inputBg.opacity(0.65))
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                }
            }
            .fbCardStyle()
        }
    }

    // MARK: - Tab 6: Giới thiệu & Bản quyền (DTS@2026)

    @ViewBuilder
    private var aboutTabContent: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(FBTheme.blue)
                    .frame(width: 68, height: 68)
                Image(systemName: "tv.and.mediabox.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white)
            }

            Text("DTS")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(FBTheme.blue)

            Text("Phiên bản 1.0.0 · Bản dựng chuyên dụng iOS")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(FBTheme.textSecondary)

            Text("© 2026 DTS@2026")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(FBTheme.blue)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(FBTheme.blueSoft)
                .clipShape(Capsule())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .fbCardStyle()

        VStack(alignment: .leading, spacing: 8) {
            Label("Giao diện hiển thị", systemImage: isDarkMode ? "moon.fill" : "sun.max.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)
            Toggle(isOn: $isDarkMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Chế độ Tối (Dark Mode)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(FBTheme.textPrimary)
                    Text("Giảm chói mắt khi làm việc buổi tối hoặc trong phòng kỹ thuật.")
                        .font(.system(size: 11))
                        .foregroundColor(FBTheme.textSecondary)
                }
            }
            .tint(FBTheme.blue)
        }
        .fbCardStyle()

        VStack(alignment: .leading, spacing: 8) {
            Label("Giới thiệu ứng dụng", systemImage: "app.badge.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            Text("DTS ADB là công cụ kỹ thuật trên iPhone giúp quét mạng LAN, kết nối ADB TCP/IP trực tiếp tới Android Box, gửi lệnh nhanh, cài APK, quản lý ứng dụng cài đặt/hệ thống, theo dõi lịch sử lắp đặt và xuất báo cáo Excel tiện lợi.")
                .font(.system(size: 13))
                .foregroundColor(FBTheme.textPrimary)
                .lineSpacing(3)
        }
        .fbCardStyle()

        // Tên hiển thị & Cấu hình Firebase (dts-1f1a8)
        VStack(alignment: .leading, spacing: 10) {
            Label("Cài đặt & Tên hiển thị", systemImage: "gearshape.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            VStack(alignment: .leading, spacing: 4) {
                Text("Tên hiển thị của bạn (ghi vào nhật ký nhóm)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(FBTheme.textSecondary)
                TextField("VD: Anh Tuấn - Kỹ thuật", text: $teamSync.displayName)
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(FBTheme.inputBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onChange(of: teamSync.displayName) { _ in
                        store.currentActorName = teamSync.effectiveActorName
                    }
            }

        }
        .fbCardStyle()

        VStack(alignment: .leading, spacing: 8) {
            Label("Tính năng nổi bật (DTS 6.8)", systemImage: "sparkles")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            aboutFeatureRow(icon: "personalhotspot", color: FBTheme.green, title: "Quét LAN & Tự nhận diện Hotspot / Wi-Fi", desc: "Tự phân biệt iPhone phát Hotspot (quét siêu nhanh 13 IP 172.20.10.2–14), bắt Wi-Fi (en0) hay 4G/5G; kết nối ADB thuần Swift 1 socket TCP.")
            aboutFeatureRow(icon: "barcode", color: FBTheme.blue, title: "Nhận diện MAC & giữ tên bền vững", desc: "Tự lấy MAC làm tên mặc định, lưu vĩnh viễn khi đổi tên và không mất Box cũ khi đổi mạng.")
            aboutFeatureRow(icon: "terminal.fill", color: FBTheme.blue, title: "Lệnh, Công cụ & Quản lý Ứng dụng", desc: "Chẩn đoán CPU/RAM/bộ nhớ, nguồn & Recovery, đồng bộ giờ từ iPhone, cài nhiều APK 1 lúc, tách app Cài đặt và Hệ thống.")
            aboutFeatureRow(icon: "square.grid.2x2.fill", color: FBTheme.amber, title: "Tab Tiện ích riêng", desc: "Tải & cài 1 chạm tvOS / tvMacOS Launcher (hỗ trợ Android 7.0+), đổi Launcher mặc định (dò chuẩn trước khi tắt gốc) & CleanYourTV.")
            aboutFeatureRow(icon: "wrench.and.screwdriver.fill", color: FBTheme.green, title: "Lắp đặt 5 danh sách & Nhật ký vĩnh viễn", desc: "Chia riêng 4 dịch vụ (Quốc tế, Nhật, Newhome, Sakura) + Đã thu hồi (khoá chuyển DV), quét OCR MAC, đổi MAC/chuyển DV trực tiếp bằng Liquid Glass sheet.")
            aboutFeatureRow(icon: "location.fill", color: FBTheme.blue, title: "GPS tiếng Việt chi tiết", desc: "Tự lấy đầy đủ số nhà, ngõ/đường, phường/xã, quận/huyện theo định dạng Việt Nam.")
            aboutFeatureRow(icon: "icloud.and.arrow.up.fill", color: FBTheme.green, title: "Đồng bộ Nhóm Firebase (không cần login)", desc: "Lưu kép Local + Cloud chỉ riêng phần Lắp đặt & Nhật ký, tự đẩy khi có mạng, tách nhóm bằng mã mời & gắn tên người thao tác.")
            aboutFeatureRow(icon: "doc.richtext.fill", color: FBTheme.amber, title: "Excel .xlsx đa sheet & Bản đồ kép", desc: "Xuất Excel thật gồm Báo cáo ADB, Lắp đặt, NhatKy ThayDoi & ThongKe (lọc tới 1 năm / tuỳ chỉnh), bản đồ kép & sao lưu JSON v4.")
        }
        .fbCardStyle()

        VStack(alignment: .leading, spacing: 6) {
            Label("Thông tin bản quyền", systemImage: "c.circle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)

            Text("Bản quyền thuộc về DTS@2026.")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(FBTheme.textPrimary)
            Text("Mọi quyền đối với giao diện, mã nguồn tùy biến, quy trình nghiệp vụ DTS ADB và báo cáo được bảo lưu bởi DTS@2026.")
                .font(.system(size: 12))
                .foregroundColor(FBTheme.textSecondary)
                .lineSpacing(2)
        }
        .fbCardStyle()
    }

    private func aboutFeatureRow(icon: String, color: Color, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(FBTheme.textPrimary)
                Text(desc)
                    .font(.system(size: 11.5))
                    .foregroundColor(FBTheme.textSecondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func summaryTile(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(FBTheme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(FBTheme.inputBg)
        .clipShape(RoundedRectangle(cornerRadius: 10))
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
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [FBTheme.border, FBTheme.border.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 2)
    }
}
