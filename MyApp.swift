
import SwiftUI

@main
struct MyApp: App {

    @StateObject private var store = DeviceStore()

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}

