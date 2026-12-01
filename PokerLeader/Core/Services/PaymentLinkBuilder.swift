import Foundation

enum PaymentProvider: String, CaseIterable, Codable, Identifiable {
    case paypal
    case venmo
    case revolut
    case monzo
    case cashapp

    var id: String { rawValue }

    /// Offered first when someone hasn't picked a default.
    static let defaultChoice: PaymentProvider = .paypal

    var displayName: String {
        switch self {
        case .paypal: "PayPal"
        case .venmo: "Venmo"
        case .revolut: "Revolut"
        case .monzo: "Monzo"
        case .cashapp: "Cash App"
        }
    }

    var usernamePlaceholder: String {
        switch self {
        case .paypal: "paypal.me username"
        case .venmo: "Venmo username"
        case .revolut: "revolut.me username"
        case .monzo: "monzo.me username"
        case .cashapp: "$cashtag"
        }
    }

    /// Venmo and Cash App only move US dollars, Monzo only pounds.
    func supports(currencyCode: String) -> Bool {
        switch self {
        case .paypal, .revolut: true
        case .venmo, .cashapp: currencyCode.uppercased() == "USD"
        case .monzo: currencyCode.uppercased() == "GBP"
        }
    }

    private var hosts: [String] {
        switch self {
        case .paypal: ["paypal.me", "paypal.com"]
        case .venmo: ["venmo.com", "account.venmo.com"]
        case .revolut: ["revolut.me"]
        case .monzo: ["monzo.me"]
        case .cashapp: ["cash.app", "cash.me"]
        }
    }

    /// Turns `@sam`, `$sam`, `paypal.me/sam/10` or a full URL into `sam`.
    /// Returns nil when nothing usable is left.
    func normalize(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let lowered = text.lowercased()
        for scheme in ["https://", "http://"] where lowered.hasPrefix(scheme) {
            text = String(text.dropFirst(scheme.count))
        }
        if text.lowercased().hasPrefix("www.") {
            text = String(text.dropFirst(4))
        }

        var parts = text.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if let first = parts.first, hosts.contains(first.lowercased()) {
            parts.removeFirst()
        }
        if parts.first?.lowercased() == "u" {
            parts.removeFirst()
        }
        guard var handle = parts.first else { return nil }

        if let query = handle.firstIndex(of: "?") {
            handle = String(handle[..<query])
        }
        while let first = handle.first, first == "@" || first == "$" {
            handle.removeFirst()
        }

        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        handle = String(handle.unicodeScalars.filter { allowed.contains($0) })
        return handle.isEmpty ? nil : handle
    }
}

struct PaymentProfile: Codable, Equatable {
    var handles: [PaymentProvider: String]
    var preferred: PaymentProvider?

    static let empty = PaymentProfile(handles: [:], preferred: nil)

    init(handles: [PaymentProvider: String] = [:], preferred: PaymentProvider? = nil) {
        var cleaned: [PaymentProvider: String] = [:]
        for (provider, raw) in handles {
            if let handle = provider.normalize(raw) {
                cleaned[provider] = handle
            }
        }
        self.handles = cleaned
        self.preferred = preferred.flatMap { cleaned[$0] == nil ? nil : $0 }
    }

    var isEmpty: Bool { handles.isEmpty }

    /// Keyed by provider raw value so the JSON matches `profiles.payment_handles`.
    var rawHandles: [String: String] {
        Dictionary(uniqueKeysWithValues: handles.map { ($0.key.rawValue, $0.value) })
    }

    init(rawHandles: [String: String]?, preferred: String?) {
        var handles: [PaymentProvider: String] = [:]
        for (key, value) in rawHandles ?? [:] {
            if let provider = PaymentProvider(rawValue: key) {
                handles[provider] = value
            }
        }
        self.init(handles: handles, preferred: preferred.flatMap(PaymentProvider.init(rawValue:)))
    }

    enum CodingKeys: String, CodingKey {
        case handles
        case preferred
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            rawHandles: try container.decodeIfPresent([String: String].self, forKey: .handles),
            preferred: try container.decodeIfPresent(String.self, forKey: .preferred)
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rawHandles, forKey: .handles)
        try container.encodeIfPresent(preferred?.rawValue, forKey: .preferred)
    }
}

struct PaymentLink: Identifiable, Equatable {
    let provider: PaymentProvider
    let url: URL

    var id: String { provider.rawValue }

    /// The link without the scheme, for message text.
    var displayText: String {
        let text = url.absoluteString
        return text.hasPrefix("https://") ? String(text.dropFirst(8)) : text
    }
}

enum PaymentLinkBuilder {
    static let defaultNote = "Settle up"

    static func url(
        provider: PaymentProvider,
        handle: String,
        amount: Decimal,
        currencyCode: String,
        note: String = defaultNote
    ) -> URL? {
        guard let handle = provider.normalize(handle) else { return nil }
        let value = amountString(amount)
        let currency = currencyCode.uppercased()

        var components = URLComponents()
        components.scheme = "https"

        switch provider {
        case .paypal:
            components.host = "paypal.me"
            components.path = "/\(handle)/\(value)\(currency)"
        case .venmo:
            components.host = "venmo.com"
            components.path = "/\(handle)"
            components.queryItems = [
                URLQueryItem(name: "txn", value: "pay"),
                URLQueryItem(name: "amount", value: value),
                URLQueryItem(name: "note", value: note)
            ]
        case .revolut:
            components.host = "revolut.me"
            components.path = "/\(handle)"
        case .monzo:
            components.host = "monzo.me"
            components.path = "/\(handle)/\(value)"
            components.queryItems = [URLQueryItem(name: "d", value: note)]
        case .cashapp:
            components.host = "cash.app"
            components.path = "/$\(handle)/\(value)"
        }

        return components.url
    }

    /// Providers the recipient can be paid with in this currency, preferred first.
    static func options(for profile: PaymentProfile?, currencyCode: String) -> [PaymentProvider] {
        guard let profile else { return [] }
        let available = PaymentProvider.allCases.filter {
            profile.handles[$0] != nil && $0.supports(currencyCode: currencyCode)
        }
        let preferred = profile.preferred ?? .defaultChoice
        guard available.contains(preferred) else { return available }
        return [preferred] + available.filter { $0 != preferred }
    }

    static func links(
        for profile: PaymentProfile?,
        amount: Decimal,
        currencyCode: String,
        note: String = defaultNote
    ) -> [PaymentLink] {
        guard let profile else { return [] }
        return options(for: profile, currencyCode: currencyCode).compactMap { provider in
            guard
                let handle = profile.handles[provider],
                let url = url(provider: provider, handle: handle, amount: amount, currencyCode: currencyCode, note: note)
            else { return nil }
            return PaymentLink(provider: provider, url: url)
        }
    }

    /// Always two decimals with a `.` separator, whatever the phone's locale.
    static func amountString(_ amount: Decimal) -> String {
        var value = amount.clampedToNonNegative
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 2, .plain)
        return amountFormatter.string(from: rounded as NSDecimalNumber) ?? "\(rounded)"
    }

    private static let amountFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    /// Matches `profiles.handle_lower`, e.g. `@sam`.
    static func profileKey(for handle: String?) -> String? {
        guard
            let normalized = MemberModel.normalizedHandle(handle),
            !MemberModel.isPlaceholderHandle(normalized)
        else { return nil }
        return normalized.lowercased()
    }
}
