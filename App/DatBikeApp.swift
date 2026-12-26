import SwiftUI

@main
struct DatBikeApp: App {
    @State private var model = AppModel()
    @State private var map = StationMapController()

    var body: some Scene {
        WindowGroup {
            RootView(model: model, map: map)
                .preferredColorScheme(.dark)
        }
    }
}

enum AppVersion {
    static let version = value("CFBundleShortVersionString")
    static let build = value("CFBundleVersion")

    private static func value(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
    }
}
