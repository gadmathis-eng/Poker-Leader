import SwiftData
import SwiftUI

struct ProfileSettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.displayName) private var displayName = MemberModel.placeholderName
    @AppStorage(SettingsKey.playerHandle) private var playerHandle = MemberModel.placeholderHandle
    @AppStorage(SettingsKey.countryCode) private var countryCode = ""
    @AppStorage(SettingsKey.preferredCurrencyCode) private var preferredCurrencyCode = CurrencyPreferences.defaultCurrencyCode
    @State private var showProfileControls = false
    @State private var settingsInitialTab: SettingsTab = .profile
    @AppStorage(SettingsKey.paymentHandles) private var storedPaymentProfile = ""
    @State private var showAddFriend = false
    @State private var showGetPaid = false
    @State private var showSignIn = false
    @State private var authManager = SupabaseAuthManager.shared
    @State private var rateStatusText = ExchangeRateService.shared.rateStatusText
    @Query private var circles: [CircleModel]
    @Query(sort: \FriendRequestModel.createdAt, order: .reverse) private var friendRequests: [FriendRequestModel]

    private var currentMember: MemberModel? {
        circles.flatMap(\.members).first(where: \.isCurrentUser)
    }

    private var profileDisplayName: String {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if MemberModel.isPlaceholderName(trimmedName), let profileHandle {
            return profileHandle
        }
        return trimmedName.isEmpty ? currentMember?.displayName(preferredHandle: playerHandle) ?? MemberModel.placeholderName : trimmedName
    }

    private var profileHandle: String? {
        currentMember?.handle ?? MemberModel.normalizedHandle(playerHandle)
    }

    private var currentUserMemberIds: Set<UUID> {
        Set(circles.flatMap(\.members).filter(\.isCurrentUser).map(\.id))
    }

    private var playerSessionResults: [PlayerSessionStats.Result] {
        PlayerSessionStats.results(
            circles: circles,
            memberIds: currentUserMemberIds,
            displayName: displayName,
            preferredCurrencyCode: preferredCurrencyCode
        )
    }

    private var totalWon: Decimal {
        PlayerSessionStats.convertedNetTotal(in: playerSessionResults)
    }

    private var bestNight: Decimal {
        PlayerSessionStats.bestNightAmount(in: playerSessionResults)
    }

    private var worstNight: Decimal {
        PlayerSessionStats.worstNightAmount(in: playerSessionResults)
    }

    private var bestNightHighlight: PlayerSessionHighlight? {
        PlayerSessionStats.bestNight(in: playerSessionResults)
    }

    private var worstNightHighlight: PlayerSessionHighlight? {
        PlayerSessionStats.worstNight(in: playerSessionResults)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    profileHeader

                    statGrid

                    Button {
                        settingsInitialTab = .currency
                        showProfileControls = true
                    } label: {
                        HStack(spacing: 12) {
                            Text(MoneyFormatting.currencySymbol(for: preferredCurrencyCode))
                                .font(.headline.weight(.bold))
                                .frame(width: 36, height: 36)
                                .background(AppTheme.background)
                                .foregroundStyle(AppTheme.text)
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Currency")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppTheme.text)
                                Text(preferredCurrencyLabel)
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.muted)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.muted)
                        }
                        .padding()
                        .background(AppTheme.card)
                        .foregroundStyle(AppTheme.text)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
                                .stroke(AppTheme.cardBorder)
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        showGetPaid = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "banknote")
                                .font(.headline.weight(.bold))
                                .frame(width: 36, height: 36)
                                .background(AppTheme.background)
                                .foregroundStyle(AppTheme.text)
                                .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Get paid")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AppTheme.text)
                                Text(getPaidLabel)
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.muted)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.muted)
                        }
                        .padding()
                        .background(AppTheme.card)
                        .foregroundStyle(AppTheme.text)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
                                .stroke(AppTheme.cardBorder)
                        )
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 12) {
                        Text(rateStatusText)
                            .font(.caption)
                            .foregroundStyle(AppTheme.muted)

                        Button {
                            showAddFriend = true
                        } label: {
                            Label("Add friend", systemImage: "person.badge.plus")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(AppTheme.card)
                                .foregroundStyle(AppTheme.text)
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                                .overlay(
                                    RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
                                        .stroke(AppTheme.cardBorder)
                                )
                        }
                        .buttonStyle(.plain)

                        if !outgoingFriendRequests.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("FRIEND REQUESTS")
                                    .font(.caption2.weight(.bold))
                                    .tracking(AppTheme.sectionTracking)
                                    .foregroundStyle(AppTheme.muted)

                                ForEach(outgoingFriendRequests) { request in
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(request.targetDisplayName ?? request.targetHandle)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(AppTheme.text)
                                            Text(request.targetHandle)
                                                .font(.caption)
                                                .foregroundStyle(AppTheme.muted)
                                        }
                                        Spacer()
                                        Text(friendRequestStatusLabel(request.status))
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(AppTheme.positive)
                                    }
                                    .padding(12)
                                    .background(AppTheme.card)
                                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .hardTopScrollEdge()
            .background(AppTheme.background)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                rateStatusText = ExchangeRateService.shared.rateStatusText
                Task {
                    await authManager.refreshSession()
                    await ExchangeRateService.shared.refreshIfNeeded()
                    rateStatusText = ExchangeRateService.shared.rateStatusText
                    await syncUserProfileIfNeeded()
                    if authManager.isSignedIn {
                        await CloudSyncCoordinator.syncAll(
                            context: context,
                            displayName: displayName,
                            playerHandle: playerHandle
                        )
                    }
                }
            }
            .sheet(isPresented: $showProfileControls) {
                SettingsSheet(
                    isPresented: $showProfileControls,
                    displayName: $displayName,
                    playerHandle: $playerHandle,
                    countryCode: $countryCode,
                    preferredCurrencyCode: $preferredCurrencyCode,
                    initialTab: settingsInitialTab
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .onChange(of: showProfileControls) { _, isShowing in
                if !isShowing {
                    settingsInitialTab = .profile
                }
            }
            .sheet(isPresented: $showGetPaid) {
                GetPaidSheet()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showAddFriend) {
                AddFriendSheet()
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showSignIn) {
                SignInSheet()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private var outgoingFriendRequests: [FriendRequestModel] {
        friendRequests.filter { $0.status == .pending || $0.status == .sent }
    }

    private func friendRequestStatusLabel(_ status: FriendRequestStatus) -> String {
        switch status {
        case .pending:
            return "Pending"
        case .sent:
            return "Sent"
        case .accepted:
            return "Accepted"
        case .declined:
            return "Declined"
        }
    }

    private func syncUserProfileIfNeeded() async {
        guard
            SupabaseBootstrap.isConfigured,
            authManager.isSignedIn,
            let handle = profileHandle,
            !MemberModel.isPlaceholderHandle(handle)
        else {
            return
        }

        try? await SupabaseSyncService.shared.upsertUserProfile(
            handle: handle,
            displayName: profileDisplayName
        )

        let paymentProfile = PaymentProfileStorage.decode(storedPaymentProfile)
        if !paymentProfile.isEmpty {
            try? await SupabaseSyncService.shared.updatePaymentProfile(paymentProfile)
        }
    }

    private var getPaidLabel: String {
        let providers = PaymentProvider.allCases.filter {
            PaymentProfileStorage.decode(storedPaymentProfile).handles[$0] != nil
        }
        guard !providers.isEmpty else { return "Add PayPal, Venmo, Revolut, Monzo or Cash App" }
        return providers.map(\.displayName).joined(separator: " · ")
    }

    private var profileHeader: some View {
        VStack(spacing: 14) {
            HStack {
                Spacer()
                Button {
                    settingsInitialTab = .profile
                    showProfileControls = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.text)
                        .frame(width: 42, height: 42)
                        .background(AppTheme.card)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AppTheme.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            Text("PLAYER PROFILE")
                .font(.caption2.weight(.bold))
                .tracking(AppTheme.sectionTracking)
                .foregroundStyle(AppTheme.gold.opacity(0.75))

            Text(String(profileDisplayName.prefix(1)).uppercased())
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(AppTheme.contrastText)
                .frame(width: 92, height: 92)
                .background(Circle().fill(AppTheme.gold))
                .overlay(Circle().stroke(AppTheme.contrastText.opacity(0.4), lineWidth: 4))
                .overlay(Circle().stroke(AppTheme.gold.opacity(0.8), lineWidth: 1).padding(-5))

            VStack(spacing: 8) {
                Text(profileDisplayName)
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(AppTheme.text)

                HStack(spacing: 10) {
                    if let handle = profileHandle {
                        Text(handle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.gold)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(AppTheme.gold.opacity(0.14))
                            .clipShape(Capsule())
                    }

                    Text(profileSubtitle)
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)
                }
            }
        }
    }

    private var preferredCurrencyLabel: String {
        if let option = CurrencyPreferences.options.first(where: { $0.currencyCode == preferredCurrencyCode }) {
            return "\(option.currencyCode) · \(option.currencyName)"
        }
        return preferredCurrencyCode
    }

    private var profileSubtitle: String {
        let circleNames = circles
            .filter { circle in circle.members.contains(where: \.isCurrentUser) }
            .map(\.name)

        return circleNames.first ?? "No circle yet"
    }

    private var statGrid: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                statBox(
                    title: "TOTAL",
                    value: MoneyFormatting.format(totalWon, currencyCode: preferredCurrencyCode),
                    tint: totalWon < 0 ? AppTheme.negative : AppTheme.positive
                )
                NavigationLink {
                    ProfileGamesDetailView(
                        displayName: currentMember?.displayName ?? displayName,
                        preferredCurrencyCode: preferredCurrencyCode
                    )
                } label: {
                    statBox(
                        title: "GAMES",
                        value: "\(playerSessionResults.count)",
                        tint: AppTheme.text
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 14) {
                statBoxLink(
                    title: "BEST NIGHT",
                    value: MoneyFormatting.format(bestNight, currencyCode: preferredCurrencyCode),
                    tint: AppTheme.positive,
                    highlight: bestNightHighlight
                )
                statBoxLink(
                    title: "WORST NIGHT",
                    value: MoneyFormatting.format(worstNight, currencyCode: preferredCurrencyCode),
                    tint: worstNight < 0 ? AppTheme.negative : AppTheme.text,
                    highlight: worstNightHighlight
                )
            }
        }
    }

    private func statBoxLink(
        title: String,
        value: String,
        tint: Color,
        highlight: PlayerSessionHighlight?
    ) -> some View {
        Group {
            if let highlight {
                NavigationLink {
                    HistorySessionDetailView(session: highlight.session, circle: highlight.circle)
                } label: {
                    statBox(title: title, value: value, tint: tint)
                }
                .buttonStyle(.plain)
            } else {
                statBox(title: title, value: value, tint: tint)
            }
        }
    }

    private func statBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption2.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(AppTheme.muted)

            Text(value)
                .font(.title.weight(.heavy))
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .padding()
        .background(AppTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: 1)
        )
    }
}
