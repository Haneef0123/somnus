import SwiftUI

@main
struct SomnusApp: App {
    @State private var model = HealthViewModel(provider: SomnusApp.makeProvider())

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .tint(.somnusAccent)
        }
    }

    /// Mock data in the Simulator (which has no Health data of its own), HealthKit on a device.
    /// Launch with `-mockEmpty` in the Simulator to see the empty / denied state.
    private static func makeProvider() -> any HealthDataProviding {
        #if targetEnvironment(simulator)
        MockProvider(isEmpty: ProcessInfo.processInfo.arguments.contains("-mockEmpty"))
        #else
        HealthKitProvider()
        #endif
    }
}
