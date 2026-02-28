import SwiftUI

@main
struct HabitusApp: App {
    init() {
        // Register custom fonts if bundled
        // For now, the app will use system font fallbacks
        // To use custom fonts:
        // 1. Add .ttf/.otf files to the project
        // 2. Add them to the Info.plist under "Fonts provided by application"
        // 3. The font names in DesignSystem.swift will automatically pick them up

        configureAppearance()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
        }
    }

    private func configureAppearance() {
        // Global navigation bar styling
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithTransparentBackground()
        navAppearance.titleTextAttributes = [
            .foregroundColor: UIColor(Color.deepSlate)
        ]
        navAppearance.largeTitleTextAttributes = [
            .foregroundColor: UIColor(Color.deepSlate)
        ]
        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
    }
}
