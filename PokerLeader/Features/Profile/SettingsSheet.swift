import SwiftData
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case profile = "Profile"
    case currency = "Currency"
    case appearance = "Appearance"

    var id: String { rawValue }
}

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @AppStorage(SettingsKey.appAppearance) private var appAppearance = AppAppearancePreference.dark.rawValue
    @Query private var circles: [CircleModel]

    @Binding var isPresented: Bool
    @Binding var displayName: String
    @Binding var playerHandle: String
    @Binding var countryCode: String
    @Binding var preferredCurrencyCode: String

    let initialTab: SettingsTab

    @State private var draftDisplayName: String
    @State private var draftCountryCode: String
    @State private var draftCurrencyCode: String
    @State private var currencySearchText = ""
    @State private var draftAppearance: AppAppearancePreference
    @State private var errorMessage: String?
    @State private var authManager = SupabaseAuthManager.shared
    @State private var showSignIn = false
    @State private var suggestedNickname = MemberModel.placeholderHandle
    @State private var isSaving = false
    @State private var selectedTab: SettingsTab = .profile
    @State private var showDeleteAccountConfirmation = false
    @State private var isDeletingAccount = false
    @State private var accountActionError: String?

    private var hasChanges: Bool {
        draftDisplayName.trimmingCharacters(in: .whitespacesAndNewlines) != displayName ||
        suggestedNickname != playerHandle ||
        draftCountryCode != countryCode ||
        CurrencyPreferences.normalizedCurrencyCode(draftCurrencyCode) != CurrencyPreferences.normalizedCurrencyCode(preferredCurrencyCode) ||
        draftAppearance.rawValue != appAppearance
    }

    private var currentUserMemberIds: Set<UUID> {
        Set(circles.flatMap(\.members).filter(\.isCurrentUser).map(\.id))
    }

    private var filteredCurrencyOptions: [CurrencyPreference] {
        let query = currencySearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return CurrencyPreferences.options }

        return CurrencyPreferences.options.filter { option in
            option.currencyCode.localizedCaseInsensitiveContains(query) ||
            option.currencyName.localizedCaseInsensitiveContains(query) ||
            option.countryName.localizedCaseInsensitiveContains(query)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }

    init(
        isPresented: Binding<Bool>,
        displayName: Binding<String>,
        playerHandle: Binding<String>,
        countryCode: Binding<String>,
        preferredCurrencyCode: Binding<String>,
        initialTab: SettingsTab = .profile
    ) {
        self._isPresented = isPresented
        self._displayName = displayName
        self._playerHandle = playerHandle
        self._countryCode = countryCode
        self._preferredCurrencyCode = preferredCurrencyCode
        self.initialTab = initialTab
        self._draftDisplayName = State(initialValue: displayName.wrappedValue)
        self._draftCountryCode = State(initialValue: countryCode.wrappedValue)
        self._draftCurrencyCode = State(initialValue: preferredCurrencyCode.wrappedValue)
        self._draftAppearance = State(initialValue: AppAppearancePreference(rawValue: UserDefaults.standard.string(forKey: SettingsKey.appAppearance) ?? "") ?? .dark)
        self._suggestedNickname = State(initialValue: playerHandle.wrappedValue)
        self._selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Settings section", selection: $selectedTab) {
                    ForEach(SettingsTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top, 12)
                .padding(.bottom, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        switch selectedTab {
                        case .profile:
                            profileTab
                        case .currency:
                            currencyTab
                        case .appearance:
                            appearanceTab
                        }

                        accountSection

                        legalSection

                        if let accountActionError {
                            Text(accountActionError)
                                .font(.caption)
                                .foregroundStyle(AppTheme.negative)
                        }
                    }
                    .padding()
                }
            }
            .background(AppTheme.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(AppTheme.muted)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await saveChanges() }
                    }
                    .disabled(!hasChanges || isSaving || errorMessage != nil)
                    .foregroundStyle(hasChanges ? AppTheme.positive : AppTheme.muted)
                }
            }
            .task(id: draftDisplayName) {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                refreshSuggestedNickname()
                validateDisplayName()
            }
            .sheet(isPresented: $showSignIn) {
                SignInSheet()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .alert("Delete account?", isPresented: $showDeleteAccountConfirmation) {
                Button("Delete account", role: .destructive) {
                    Task { await deleteAccount() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes your Pot Master account, cloud profile, owned circles, and synced data on this device.")
            }
        }
    }

    private var profileTab: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Real name", text: $draftDisplayName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding()
                    .background(AppTheme.card)
                    .foregroundStyle(AppTheme.text)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(AppTheme.negative)
                }

                Text(suggestedNickname)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(AppTheme.card)
                    .foregroundStyle(AppTheme.text)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
            }

            Text("Real names and nicknames must be unique across all Pot Master players.")
                .font(.caption)
                .foregroundStyle(AppTheme.muted)

            VStack(spacing: 0) {
                aboutRow(title: "Version", value: appVersion)
                Divider().overlay(AppTheme.cardBorder)
                aboutRow(title: "Cloud sync", value: cloudSyncStatusLabel)
            }
            .background(AppTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))

            if !cloudSyncDescription.isEmpty {
                Text(cloudSyncDescription)
                    .font(.caption)
                    .foregroundStyle(AppTheme.muted)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
            }
        }
    }

    private var accountSection: some View {
        VStack(spacing: 0) {
            aboutRow(
                title: "Account",
                value: authManager.isSignedIn ? (authManager.email ?? "Signed in") : "Not signed in"
            )

            if authManager.isSignedIn {
                Divider().overlay(AppTheme.cardBorder)
                Button {
                    Task {
                        await AccountSessionCoordinator.signOut(context: context, router: router)
                    }
                } label: {
                    HStack {
                        Text("Sign out")
                            .foregroundStyle(AppTheme.negative)
                        Spacer()
                    }
                    .font(.subheadline)
                    .padding()
                }
                .buttonStyle(.plain)

                Divider().overlay(AppTheme.cardBorder)
                Button {
                    showDeleteAccountConfirmation = true
                } label: {
                    HStack {
                        Text("Delete account")
                            .foregroundStyle(AppTheme.negative)
                        Spacer()
                    }
                    .font(.subheadline)
                    .padding()
                }
                .buttonStyle(.plain)
                .disabled(isDeletingAccount)
            } else if SupabaseBootstrap.isConfigured {
                Divider().overlay(AppTheme.cardBorder)
                Button {
                    showSignIn = true
                } label: {
                    HStack {
                        Text("Sign in")
                            .foregroundStyle(AppTheme.positive)
                        Spacer()
                    }
                    .font(.subheadline)
                    .padding()
                }
                .buttonStyle(.plain)
            }
        }
        .background(AppTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
    }

    private var legalSection: some View {
        VStack(spacing: 0) {
            Link(destination: URL(string: "https://potmaster.app/privacy/")!) {
                legalLinkRow(title: "Privacy policy")
            }
            Divider().overlay(AppTheme.cardBorder)
            Link(destination: URL(string: "https://potmaster.app/terms/")!) {
                legalLinkRow(title: "Terms of service")
            }
        }
        .background(AppTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
    }

    private func legalLinkRow(title: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(AppTheme.text)
            Spacer()
            Image(systemName: "arrow.up.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppTheme.muted)
        }
        .font(.subheadline)
        .padding()
    }

    private func deleteAccount() async {
        guard !isDeletingAccount else { return }
        isDeletingAccount = true
        accountActionError = nil
        defer { isDeletingAccount = false }

        do {
            try await AccountSessionCoordinator.deleteAccount(context: context, router: router)
            isPresented = false
            dismiss()
        } catch {
            accountActionError = error.localizedDescription
        }
    }

    private var currencyTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose the currency for your profile stats. Circle currencies are changed inside each circle.")
                .font(.caption)
                .foregroundStyle(AppTheme.muted)

            TextField("Currency code (e.g. USD, ILS, JPY)", text: $draftCurrencyCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .padding()
                .background(AppTheme.card)
                .foregroundStyle(AppTheme.text)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                .onChange(of: draftCurrencyCode) { _, newValue in
                    draftCurrencyCode = CurrencyPreferences.normalizedCurrencyCode(newValue)
                }

            TextField("Search every world currency", text: $currencySearchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .background(AppTheme.card)
                .foregroundStyle(AppTheme.text)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))

            PaginatedCurrencyList(
                options: filteredCurrencyOptions,
                selectedCurrencyCode: draftCurrencyCode
            ) { option, isLast in
                Button {
                    draftCountryCode = option.countryCode
                    draftCurrencyCode = option.currencyCode
                } label: {
                    HStack(spacing: 12) {
                        Text(MoneyFormatting.currencySymbol(for: option.currencyCode))
                            .font(.headline.weight(.bold))
                            .frame(width: 30, height: 30)
                            .background(draftCurrencyCode == option.currencyCode ? AppTheme.positive : AppTheme.background)
                            .foregroundStyle(draftCurrencyCode == option.currencyCode ? AppTheme.contrastText : AppTheme.muted)
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(MoneyFormatting.currencySymbol(for: option.currencyCode)) \(option.currencyName)")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AppTheme.text)
                            Text("\(option.currencyCode) · \(option.countryName)")
                                .font(.caption2)
                                .foregroundStyle(AppTheme.muted)
                        }

                        Spacer()

                        if draftCurrencyCode == option.currencyCode {
                            Image(systemName: "checkmark")
                                .foregroundStyle(AppTheme.positive)
                        }
                    }
                    .padding()
                }
                .buttonStyle(.plain)

                if !isLast {
                    Divider().overlay(AppTheme.cardBorder)
                }
            }
            .background(AppTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
        }
    }

    private var appearanceTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Choose how Pot Master looks on this device.")
                .font(.caption)
                .foregroundStyle(AppTheme.muted)

            HStack(spacing: 10) {
                ForEach(AppAppearancePreference.allCases) { option in
                    Button {
                        draftAppearance = option
                    } label: {
                        Label(option.title, systemImage: option.iconName)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(draftAppearance == option ? AppTheme.positive : AppTheme.background)
                            .foregroundStyle(draftAppearance == option ? AppTheme.contrastText : AppTheme.text)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(AppTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
        }
    }

    private var cloudSyncStatusLabel: String {
        if !SupabaseBootstrap.isConfigured { return "Needs setup" }
        if authManager.isSignedIn { return "Signed in" }
        return "Sign in required"
    }

    private var cloudSyncDescription: String {
        if !SupabaseBootstrap.isConfigured {
            return SupabaseBootstrap.missingConfigurationMessage
        }
        if authManager.isSignedIn {
            return ""
        }
        return "Sign in with Apple, Google, or email to sync circles and friend requests across devices."
    }

    private func aboutRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(AppTheme.text)
            Spacer()
            Text(value)
                .foregroundStyle(AppTheme.muted)
        }
        .font(.subheadline)
        .padding()
    }

    private func validateDisplayName() {
        let cleanedDisplayName = draftDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedDisplayName.isEmpty, !MemberModel.isPlaceholderName(cleanedDisplayName) else {
            errorMessage = nil
            return
        }

        if DisplayNameService.localReservedDisplayNames(in: context).contains(cleanedDisplayName.lowercased()) {
            errorMessage = SupabaseSyncError.displayNameTaken(cleanedDisplayName).errorDescription
            return
        }

        errorMessage = nil
    }

    private func refreshSuggestedNickname() {
        let cleanedDisplayName = draftDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedDisplayName.isEmpty else {
            suggestedNickname = playerHandle
            return
        }

        suggestedNickname = NicknameService.generateAvailableLocally(
            for: cleanedDisplayName,
            in: context
        )
    }

    private func saveChanges() async {
        let cleanedDisplayName = draftDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanedDisplayName.isEmpty else {
            errorMessage = "Add your name before saving."
            return
        }

        let cleanedCurrencyCode = CurrencyPreferences.normalizedCurrencyCode(draftCurrencyCode)
        guard CurrencyPreferences.isValidCurrencyCode(cleanedCurrencyCode) else {
            errorMessage = "Use a valid 3-letter ISO currency code, like USD or JPY."
            return
        }

        guard errorMessage == nil else { return }

        isSaving = true
        defer { isSaving = false }

        let nameChanged = cleanedDisplayName != displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedHandle = nameChanged ? suggestedNickname : playerHandle

        displayName = cleanedDisplayName
        playerHandle = cleanedHandle
        countryCode = CurrencyPreferences.options.first { $0.currencyCode == cleanedCurrencyCode }?.countryCode ?? draftCountryCode
        appAppearance = draftAppearance.rawValue

        persistLocalProfileChanges(displayName: cleanedDisplayName, handle: cleanedHandle)

        if CurrencyPreferences.normalizedCurrencyCode(preferredCurrencyCode) != cleanedCurrencyCode {
            preferredCurrencyCode = cleanedCurrencyCode
        }

        isPresented = false
        dismiss()

        if nameChanged {
            Task {
                try? await DisplayNameService.validateAvailable(cleanedDisplayName, in: context)
                try? await NicknameService.validateAvailable(cleanedHandle, in: context)
                if let handle = MemberModel.normalizedHandle(cleanedHandle) {
                    try? await SupabaseSyncService.shared.upsertUserProfile(
                        handle: handle,
                        displayName: cleanedDisplayName
                    )
                }
            }
        }
    }

    private func persistLocalProfileChanges(displayName: String, handle: String?) {
        for member in circles.flatMap(\.members).filter(\.isCurrentUser) {
            member.displayName = displayName
            member.initial = CircleRepository.initial(for: displayName)
            member.handle = handle
            if let circle = member.circle {
                for session in circle.sessions {
                    for player in session.players where player.memberId == member.id {
                        player.displayName = member.displayName(preferredHandle: handle)
                        player.initial = member.initial
                    }
                }

                Task {
                    try? await SupabaseSyncService.shared.upsertMember(member, in: circle)
                }
            }
        }
        try? context.save()
    }
}
