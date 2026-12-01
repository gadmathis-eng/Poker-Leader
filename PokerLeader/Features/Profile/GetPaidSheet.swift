import SwiftUI

enum PaymentProfileStorage {
    static let key = "paymentHandles"

    static func decode(_ json: String) -> PaymentProfile {
        guard
            let data = json.data(using: .utf8),
            let profile = try? JSONDecoder().decode(PaymentProfile.self, from: data)
        else { return .empty }
        return profile
    }

    static func encode(_ profile: PaymentProfile) -> String {
        guard
            let data = try? JSONEncoder().encode(profile),
            let json = String(data: data, encoding: .utf8)
        else { return "" }
        return json
    }
}

/// Where other players send money when they owe you.
struct GetPaidSheet: View {
    @AppStorage(PaymentProfileStorage.key) private var storedProfile = ""
    @AppStorage("preferredCurrencyCode") private var preferredCurrencyCode = CurrencyPreferences.defaultCurrencyCode
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var drafts: [PaymentProvider: String] = [:]
    @State private var preferred: PaymentProvider = .defaultChoice
    @State private var saveError: String?
    @State private var isSaving = false
    @FocusState private var focused: PaymentProvider?

    private var draftProfile: PaymentProfile {
        PaymentProfile(handles: drafts, preferred: preferred)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header

                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Your payment apps")
                            .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            ForEach(Array(PaymentProvider.allCases.enumerated()), id: \.element) { index, provider in
                                if index > 0 {
                                    Divider().padding(.leading, 64)
                                }
                                providerRow(provider)
                            }
                        }
                        .background(AppTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(AppTheme.cardBorder)
                        )

                        Text("Fill in any you use, then tap the circle next to the one you want people to pay you with.")
                            .font(.caption)
                            .foregroundStyle(AppTheme.muted)
                            .padding(.horizontal, 4)
                    }

                    Label("Only players you play with can see these.", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)

                    if let saveError {
                        Text(saveError)
                            .font(.caption)
                            .foregroundStyle(AppTheme.negative)
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppTheme.background)
            .safeAreaInset(edge: .bottom) { saveButton }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear(perform: load)
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(AppTheme.positive.opacity(0.15))
                    .frame(width: 72, height: 72)
                Image(systemName: "banknote.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(AppTheme.positive)
            }
            Text("Get paid")
                .font(.title.bold())
                .foregroundStyle(AppTheme.text)
            Text("After a game, anyone who owes you gets a Pay button that opens your app with the amount filled in.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var saveButton: some View {
        Button {
            Task { await save() }
        } label: {
            HStack(spacing: 8) {
                if isSaving {
                    ProgressView().tint(AppTheme.contrastText)
                }
                Text(isSaving ? "Saving…" : "Save")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(AppTheme.positive)
            .foregroundStyle(AppTheme.contrastText)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
        }
        .buttonStyle(.plain)
        .disabled(isSaving)
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(AppTheme.background)
    }

    private func providerRow(_ provider: PaymentProvider) -> some View {
        let binding = Binding(
            get: { drafts[provider] ?? "" },
            set: { drafts[provider] = $0 }
        )
        let isSelected = preferred == provider
        let testURL = draftProfile.handles[provider].flatMap {
            PaymentLinkBuilder.url(
                provider: provider,
                handle: $0,
                amount: 1,
                currencyCode: provider.supports(currencyCode: preferredCurrencyCode) ? preferredCurrencyCode : "USD"
            )
        }

        return HStack(spacing: 12) {
            PaymentProviderBadge(provider: provider, size: 38)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(provider.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                    if isSelected {
                        Text("DEFAULT")
                            .font(.system(size: 9, weight: .heavy))
                            .tracking(0.8)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppTheme.positive)
                            .foregroundStyle(AppTheme.contrastText)
                            .clipShape(Capsule())
                            .transition(.scale.combined(with: .opacity))
                    }
                    if let currency = provider.currencyBadge {
                        Text(currency)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppTheme.background)
                            .foregroundStyle(AppTheme.muted)
                            .clipShape(Capsule())
                    }
                }
                HStack(spacing: 0) {
                    Text(provider.handlePrefix)
                        .foregroundStyle(AppTheme.muted)
                    TextField("username", text: binding)
                        .focused($focused, equals: provider)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(AppTheme.text)
                        .submitLabel(.done)
                }
                .font(.subheadline)
            }

            Spacer(minLength: 4)

            if let testURL {
                Button {
                    openURL(testURL)
                } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.bold))
                        .frame(width: 30, height: 30)
                        .background(AppTheme.background)
                        .foregroundStyle(AppTheme.text)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Test \(provider.displayName) link")
            }

            Button {
                withAnimation(.snappy) { preferred = provider }
            } label: {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? AppTheme.positive : AppTheme.muted.opacity(0.5))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSelected ? "\(provider.displayName) is your default" : "Make \(provider.displayName) your default")
            .sensoryFeedback(.selection, trigger: isSelected)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(isSelected ? AppTheme.positive.opacity(0.08) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { focused = provider }
    }

    private func load() {
        let profile = PaymentProfileStorage.decode(storedProfile)
        drafts = profile.handles
        preferred = profile.preferred ?? .defaultChoice
    }

    private func save() async {
        let profile = draftProfile
        storedProfile = PaymentProfileStorage.encode(profile)
        saveError = nil

        guard SupabaseBootstrap.isConfigured, SupabaseAuthManager.shared.isSignedIn else {
            dismiss()
            return
        }

        isSaving = true
        defer { isSaving = false }
        do {
            try await SupabaseSyncService.shared.updatePaymentProfile(profile)
            dismiss()
        } catch {
            saveError = "Saved on this phone, but couldn't sync. Other players won't see it yet."
        }
    }
}
