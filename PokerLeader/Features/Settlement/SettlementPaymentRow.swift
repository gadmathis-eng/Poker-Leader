import SwiftUI

enum SettlementPaymentProfiles {
    /// Payment profiles for everyone being paid, keyed by
    /// `PaymentLinkBuilder.profileKey(for:)`. The current user's own profile
    /// comes from this phone so it shows up without a network round trip.
    @MainActor
    static func load(
        for payments: [SettlementPayment],
        ownHandle: String,
        ownProfileJSON: String
    ) async -> [String: PaymentProfile] {
        var profiles: [String: PaymentProfile] = [:]
        let handles = payments.compactMap(\.toHandle)

        if SupabaseBootstrap.isConfigured,
           SupabaseAuthManager.shared.isSignedIn,
           !handles.isEmpty,
           let fetched = try? await SupabaseSyncService.shared.fetchPaymentProfiles(handles: handles) {
            profiles = fetched
        }

        let own = PaymentProfileStorage.decode(ownProfileJSON)
        if !own.isEmpty, let key = PaymentLinkBuilder.profileKey(for: ownHandle) {
            profiles[key] = own
        }
        return profiles
    }

    static func profile(for handle: String?, in profiles: [String: PaymentProfile]) -> PaymentProfile? {
        PaymentLinkBuilder.profileKey(for: handle).flatMap { profiles[$0] }
    }

    static func isSamePlayer(_ handle: String?, _ other: String?) -> Bool {
        guard let key = PaymentLinkBuilder.profileKey(for: handle) else { return false }
        return key == PaymentLinkBuilder.profileKey(for: other)
    }
}

extension PaymentProvider {
    var tint: Color {
        switch self {
        case .paypal: Color(red: 0.0, green: 0.44, blue: 0.73)
        case .venmo: Color(red: 0.0, green: 0.55, blue: 1.0)
        case .revolut: Color(.label)
        case .monzo: Color(red: 1.0, green: 0.31, blue: 0.25)
        case .cashapp: Color(red: 0.0, green: 0.78, blue: 0.2)
        }
    }

    var handlePrefix: String {
        switch self {
        case .paypal: "paypal.me/"
        case .venmo: "@"
        case .revolut: "revolut.me/"
        case .monzo: "monzo.me/"
        case .cashapp: "$"
        }
    }

    var currencyBadge: String? {
        fixedCurrencyCode.map { "PAID IN \($0)" }
    }

    var monogram: String {
        switch self {
        case .paypal: "P"
        case .venmo: "V"
        case .revolut: "R"
        case .monzo: "M"
        case .cashapp: "$"
        }
    }
}

struct PaymentProviderBadge: View {
    let provider: PaymentProvider
    var size: CGFloat = 24

    var body: some View {
        Text(provider.monogram)
            .font(.system(size: size * 0.5, weight: .heavy, design: .rounded))
            .foregroundStyle(provider == .revolut ? Color(.systemBackground) : .white)
            .frame(width: size, height: size)
            .background(Circle().fill(provider.tint))
            .overlay(Circle().stroke(AppTheme.cardBorder))
            .accessibilityHidden(true)
    }
}

struct SettlementPaymentRow: View {
    let payment: SettlementPayment
    let currencyCode: String
    let links: [PaymentLink]
    let isMine: Bool

    var body: some View {
        HStack(spacing: 12) {
            PlayerAvatarView(initial: payment.fromInitial, size: 36)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(payment.fromName)
                    Image(systemName: "arrow.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(AppTheme.muted)
                    Text(payment.toName)
                }
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

                Text(MoneyFormatting.plain(payment.amount, currencyCode: currencyCode))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(AppTheme.positive)
            }

            Spacer(minLength: 8)

            if links.isEmpty {
                Text(isMine ? "Ask \(payment.toName) to add PayPal" : "No pay link")
                    .font(.caption)
                    .foregroundStyle(AppTheme.muted)
                    .multilineTextAlignment(.trailing)
            } else {
                PayLinkButton(links: links, style: .compact)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .foregroundStyle(AppTheme.text)
        .cardSurface(padding: 12)
        .animation(.easeOut(duration: 0.2), value: links)
    }
}

/// One tap opens the default app; press and hold for the others.
struct PayLinkButton: View {
    enum Style {
        case prominent
        case compact
    }

    let links: [PaymentLink]
    var style: Style = .prominent

    @Environment(\.openURL) private var openURL

    var body: some View {
        if let primary = links.first {
            if links.count > 1 {
                Menu {
                    ForEach(links) { link in
                        Button {
                            openURL(link.url)
                        } label: {
                            Label("Pay \(link.amountText) with \(link.provider.displayName)", systemImage: "arrow.up.right")
                        }
                    }
                } label: {
                    label(for: primary)
                } primaryAction: {
                    openURL(primary.url)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
            } else {
                Button {
                    openURL(primary.url)
                } label: {
                    label(for: primary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func label(for link: PaymentLink) -> some View {
        let provider = link.provider
        switch style {
        case .prominent:
            HStack(spacing: 8) {
                PaymentProviderBadge(provider: provider, size: 22)
                Text("Pay \(link.amountText) with \(provider.displayName)")
                    .font(.subheadline.weight(.bold))
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.bold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(AppTheme.positive)
            .foregroundStyle(AppTheme.contrastText)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
        case .compact:
            HStack(spacing: 6) {
                PaymentProviderBadge(provider: provider, size: 20)
                Text(link.isConverted ? "\(provider.displayName) \(link.amountText)" : provider.displayName)
                    .font(.caption.weight(.bold))
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.bold))
            }
            .padding(.leading, 5)
            .padding(.trailing, 10)
            .padding(.vertical, 5)
            .background(AppTheme.background)
            .foregroundStyle(AppTheme.text)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(AppTheme.cardBorder))
        }
    }
}

/// What the person holding the phone owes or is owed, pinned above the list.
struct YouOweCard: View {
    let payments: [SettlementPayment]
    let currencyCode: String
    let ownHandle: String
    let linksFor: (SettlementPayment) -> [PaymentLink]

    @AppStorage(SettingsKey.paymentHandles) private var storedPaymentProfile = ""
    @State private var showGetPaid = false

    private var owing: [SettlementPayment] {
        payments.filter { SettlementPaymentProfiles.isSamePlayer($0.fromHandle, ownHandle) }
    }

    private var owed: [SettlementPayment] {
        payments.filter { SettlementPaymentProfiles.isSamePlayer($0.toHandle, ownHandle) }
    }

    private var ownDefault: PaymentProvider {
        PaymentProfileStorage.decode(storedPaymentProfile).preferred ?? .defaultChoice
    }

    var body: some View {
        if !owing.isEmpty || !owed.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "You")
                ForEach(owing) { payment in
                    entry(
                        caption: "You owe \(payment.toName)",
                        payment: payment,
                        initial: payment.toInitial,
                        amountColor: AppTheme.text
                    ) {
                        let links = linksFor(payment)
                        if links.isEmpty {
                            Text("\(payment.toName) hasn't added a pay link yet. Ask them to add PayPal under Profile → Get paid.")
                                .font(.caption)
                                .foregroundStyle(AppTheme.muted)
                        } else {
                            PayLinkButton(links: links, style: .prominent)
                                .transition(.opacity)
                        }
                    }
                }
                ForEach(owed) { payment in
                    entry(
                        caption: "\(payment.fromName) owes you",
                        payment: payment,
                        initial: payment.fromInitial,
                        amountColor: AppTheme.positive
                    ) {
                        if let link = linksFor(payment).first {
                            ShareLink(item: requestMessage(for: payment, link: link)) {
                                secondaryLabel("Send \(payment.fromName) your \(link.provider.displayName) link", systemImage: "paperplane.fill")
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                showGetPaid = true
                            } label: {
                                secondaryLabel("Add your \(ownDefault.displayName) to get paid", provider: ownDefault)
                            }
                            .buttonStyle(.plain)
                            Text(missingLinkHint(for: payment))
                                .font(.caption)
                                .foregroundStyle(AppTheme.muted)
                        }
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
                    .stroke(AppTheme.gold.opacity(0.5))
            )
            .sheet(isPresented: $showGetPaid) {
                GetPaidSheet()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func entry<Actions: View>(
        caption: String,
        payment: SettlementPayment,
        initial: String,
        amountColor: Color,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(caption)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.muted)
                    Text(amountText(payment))
                        .font(.title2.bold())
                        .foregroundStyle(amountColor)
                }
                Spacer()
                PlayerAvatarView(initial: initial, size: 40)
            }
            actions()
        }
        .animation(.easeOut(duration: 0.2), value: linksFor(payment))
    }

    private func amountText(_ payment: SettlementPayment) -> String {
        MoneyFormatting.plain(payment.amount, currencyCode: currencyCode)
    }

    private func missingLinkHint(for payment: SettlementPayment) -> String {
        let profile = PaymentProfileStorage.decode(storedPaymentProfile)
        if profile.isEmpty {
            return "\(payment.fromName) will get a button that opens it with \(amountText(payment)) filled in."
        }
        return "There's no exchange rate from \(currencyCode.uppercased()) for your payment apps. PayPal and Revolut work in any currency."
    }

    private func requestMessage(for payment: SettlementPayment, link: PaymentLink) -> String {
        let payWith = link.isConverted
            ? "\(link.amountText) with \(link.provider.displayName)"
            : "with \(link.provider.displayName)"
        return "You owe me \(amountText(payment)) from poker night. Tap to pay \(payWith): \(link.url.absoluteString)"
    }

    private func secondaryLabel(_ title: String, systemImage: String? = nil, provider: PaymentProvider? = nil) -> some View {
        HStack(spacing: 8) {
            if let provider {
                PaymentProviderBadge(provider: provider, size: 22)
            } else if let systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.bold))
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(AppTheme.background)
        .foregroundStyle(AppTheme.text)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
                .stroke(AppTheme.cardBorder)
        )
    }
}
