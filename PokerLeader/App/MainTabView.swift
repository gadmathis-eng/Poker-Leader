import SwiftData
import SwiftUI

struct MainTabView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @AppStorage(SettingsKey.displayName) private var displayName = MemberModel.placeholderName
    @AppStorage(SettingsKey.appAppearance) private var appAppearance = AppAppearancePreference.dark.rawValue
    @AppStorage(SettingsKey.playerHandle) private var playerHandle = MemberModel.placeholderHandle
    @State private var selectedTab = 0
    @State private var showSignIn = false
    @State private var showProfileOnboarding = false
    @State private var authManager = SupabaseAuthManager.shared
    /// Set when the sign-in sheet is closed without signing in, so the player
    /// still gets a name instead of "Your name".
    @State private var didSkipSignIn = false

    private var needsProfileOnboarding: Bool {
        MemberModel.isPlaceholderName(displayName)
            && (!SupabaseBootstrap.isConfigured || authManager.isSignedIn || didSkipSignIn)
    }

    private var needsSignIn: Bool {
        SupabaseBootstrap.isConfigured && !authManager.isSignedIn
    }

    private var appearancePreference: AppAppearancePreference {
        AppAppearancePreference(rawValue: appAppearance) ?? .dark
    }

    private var currentUserTabLabel: String {
        MemberModel.isPlaceholderName(displayName) ? MemberModel.placeholderName : displayName
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            CirclesHomeView()
                .tabItem { Label("Circles", systemImage: "person.3.fill") }
                .tag(0)

            HistoryView()
                .tabItem { Label("History", systemImage: "clock.fill") }
                .tag(1)

            TableView()
                .tabItem { Label("Table", systemImage: "table.furniture.fill") }
                .tag(2)

            LeaderboardView()
                .tabItem { Label("Board", systemImage: "trophy.fill") }
                .tag(3)

            ProfileSettingsView()
                .tabItem { Label(currentUserTabLabel, systemImage: "person.fill") }
                .tag(4)
        }
        .background(AppTheme.background)
        .tint(AppTheme.positive)
        .preferredColorScheme(appearancePreference.colorScheme)
        .sheet(isPresented: $showProfileOnboarding) {
            ProfileOnboardingSheet(displayName: $displayName, playerHandle: $playerHandle)
                .modelContext(context)
                .presentationDetents([.medium])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showSignIn, onDismiss: {
            if !authManager.isSignedIn {
                didSkipSignIn = true
            }
        }) {
            SignInSheet()
                .modelContext(context)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(needsSignIn)
        }
        .onAppear {
            showProfileOnboarding = needsProfileOnboarding
            if router.pendingTableInviteCode != nil || router.pendingCreateTable {
                selectedTab = 2
            }
        }
        .task {
            updateRouterCurrentUser()
            // Signing in flips `isSignedIn`, and the `onChange` below does the sync.
            await authManager.refreshSession()
            showProfileOnboarding = needsProfileOnboarding
            if needsSignIn && !needsProfileOnboarding {
                showSignIn = true
            }
        }
        .onChange(of: router.pendingSettlementSessionId) { _, sessionId in
            if sessionId != nil {
                selectedTab = 0
            }
        }
        .onChange(of: router.pendingTableInviteCode) { _, code in
            if code != nil {
                selectedTab = 2
            }
        }
        .onChange(of: router.pendingCreateTable) { _, pending in
            if pending {
                selectedTab = 2
            }
        }
        .onChange(of: router.homeRequest) { _, _ in
            selectedTab = 0
            router.popToRoot()
        }
        .onChange(of: authManager.isSignedIn) { _, signedIn in
            if signedIn {
                Task {
                    await CloudSyncCoordinator.restoreAccountAndSync(context: context)
                    updateRouterCurrentUser()
                }
            } else {
                selectedTab = 0
                router.popToRoot()
                if SupabaseBootstrap.isConfigured {
                    showSignIn = true
                }
            }
        }
        .onChange(of: needsProfileOnboarding) { _, needsOnboarding in
            showProfileOnboarding = needsOnboarding
            if !needsOnboarding && needsSignIn && !didSkipSignIn {
                showSignIn = true
            }
        }
    }

    private func updateRouterCurrentUser() {
        let descriptor = FetchDescriptor<MemberModel>(predicate: #Predicate { $0.isCurrentUser })
        if let me = try? context.fetch(descriptor).first {
            router.currentUserMemberId = me.id
        } else {
            router.currentUserMemberId = nil
        }
    }
}
