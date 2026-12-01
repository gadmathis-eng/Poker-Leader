import SwiftUI
import SwiftData

@main
struct PokerLeaderApp: App {
    let container = ModelContainerSetup.makeContainer()
    @State private var router = AppRouter()

    init() {
        SupabaseBootstrap.configureIfPossible()
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .modelContainer(container)
                .environment(router)
                .overlay(LaunchIconSplash())
                .onOpenURL { url in
                    if !router.handleDeepLink(url) {
                        SupabaseAuthManager.shared.handleOpenURL(url)
                    }
                }
                .onAppear {
                    let context = container.mainContext
                    SampleDataSeeder.seedIfNeeded(context: context)
                    PlayerNicknameMigration.run(context: context)
                    CircleRepository(context: context).removeLocalPlaceholderDuplicates()
                    Task { await ExchangeRateService.shared.refreshIfNeeded() }
                }
        }
    }
}
