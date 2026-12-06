import SwiftUI

@main
struct AirchiveApp: App {
    @State private var app = AppModel()

    init() {
        FlightActivity.endOrphans()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
        }
    }
}
