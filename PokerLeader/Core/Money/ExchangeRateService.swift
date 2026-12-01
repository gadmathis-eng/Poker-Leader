import Foundation

struct ExchangeRateSnapshot: Codable, Equatable {
    let baseCurrencyCode: String
    let ratesPerBase: [String: String]
    let updatedAt: Date

    init(baseCurrencyCode: String = "USD", ratesPerBase: [String: Decimal], updatedAt: Date) {
        self.baseCurrencyCode = CurrencyPreferences.normalizedCurrencyCode(baseCurrencyCode)
        self.ratesPerBase = Dictionary(
            uniqueKeysWithValues: ratesPerBase.map { code, rate in
                (CurrencyPreferences.normalizedCurrencyCode(code), NSDecimalNumber(decimal: rate).stringValue)
            }
        )
        self.updatedAt = updatedAt
    }

    func ratePerBase(for currencyCode: String) -> Decimal? {
        let code = CurrencyPreferences.normalizedCurrencyCode(currencyCode)
        if code == baseCurrencyCode {
            return 1
        }
        return ratesPerBase[code].flatMap { Decimal(string: $0) }
    }
}

protocol ExchangeRateProvider {
    func fetchLatestRates() async throws -> ExchangeRateSnapshot
}

/// Daily rates from open.er-api.com, which needs no API key.
struct LiveExchangeRateProvider: ExchangeRateProvider {
    private static let url = URL(string: "https://open.er-api.com/v6/latest/USD")!

    func fetchLatestRates() async throws -> ExchangeRateSnapshot {
        var request = URLRequest(url: Self.url)
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try Self.parse(data)
    }

    static func parse(_ data: Data) throws -> ExchangeRateSnapshot {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard payload.result == "success", !payload.rates.isEmpty else {
            throw URLError(.cannotParseResponse)
        }
        // Through a string so 0.79 stays 0.79 rather than 0.7899999999.
        let rates = payload.rates.compactMapValues { Decimal(string: String($0)) }
        return ExchangeRateSnapshot(
            baseCurrencyCode: payload.baseCode,
            ratesPerBase: rates,
            updatedAt: Date(timeIntervalSince1970: payload.timeLastUpdateUnix)
        )
    }

    private struct Payload: Decodable {
        let result: String
        let baseCode: String
        let timeLastUpdateUnix: TimeInterval
        let rates: [String: Double]

        enum CodingKeys: String, CodingKey {
            case result
            case baseCode = "base_code"
            case timeLastUpdateUnix = "time_last_update_unix"
            case rates
        }
    }
}

/// Used until the first live rates arrive.
enum BuiltInExchangeRates {
    static let ratesPerUSD: [String: Decimal] = [
        "USD": 1,
        "GBP": 0.79,
        "EUR": 0.92,
        "ILS": 3.72,
        "CAD": 1.36,
        "AUD": 1.51,
        "JPY": 157.0,
        "CHF": 0.89,
        "CNY": 7.24,
        "HKD": 7.81,
        "SGD": 1.35,
        "NZD": 1.64,
        "SEK": 10.5,
        "NOK": 10.7,
        "DKK": 6.86,
        "PLN": 3.99,
        "CZK": 22.9,
        "HUF": 360.0,
        "RON": 4.58,
        "BGN": 1.80,
        "TRY": 32.6,
        "MXN": 18.0,
        "BRL": 5.42,
        "ARS": 905.0,
        "CLP": 940.0,
        "COP": 4100.0,
        "PEN": 3.75,
        "ZAR": 18.2,
        "INR": 83.5,
        "KRW": 1380.0,
        "THB": 36.7,
        "MYR": 4.71,
        "IDR": 16200.0,
        "PHP": 58.5,
        "VND": 25400.0,
        "AED": 3.67,
        "SAR": 3.75,
        "QAR": 3.64,
        "KWD": 0.31,
        "BHD": 0.38,
        "OMR": 0.38,
        "EGP": 48.0,
        "MAD": 9.95,
        "NGN": 1500.0,
        "KES": 129.0,
        "GHS": 15.0,
        "RUB": 89.0,
        "UAH": 40.5
    ]
}

struct ExchangeRateCache {
    private let defaults: UserDefaults
    /// Versioned so caches holding the built-in rates under today's date,
    /// saved by earlier builds, are not mistaken for live ones.
    private let key = "cachedExchangeRates.v2"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> ExchangeRateSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ExchangeRateSnapshot.self, from: data)
    }

    func save(_ snapshot: ExchangeRateSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }
}

/// Read from SwiftUI on the main thread and refreshed from a background task,
/// so the rates sit behind a lock.
final class ExchangeRateService: @unchecked Sendable {
    static let shared = ExchangeRateService()

    private let provider: ExchangeRateProvider
    private let cache: ExchangeRateCache
    private let lock = NSLock()
    private var storedSnapshot: ExchangeRateSnapshot
    private var isRefreshing = false

    var snapshot: ExchangeRateSnapshot {
        lock.withLock { storedSnapshot }
    }

    private let refreshInterval: TimeInterval = 24 * 60 * 60

    /// True until rates have been fetched at least once on this device.
    var isUsingBuiltInRates: Bool {
        snapshot.updatedAt == .distantPast
    }

    init(
        provider: ExchangeRateProvider = LiveExchangeRateProvider(),
        cache: ExchangeRateCache = ExchangeRateCache()
    ) {
        self.provider = provider
        self.cache = cache
        self.storedSnapshot = cache.load()
            ?? ExchangeRateSnapshot(ratesPerBase: BuiltInExchangeRates.ratesPerUSD, updatedAt: .distantPast)
    }

    func refreshIfNeeded(now: Date = .now) async {
        let shouldRefresh = lock.withLock {
            guard !isRefreshing, now.timeIntervalSince(storedSnapshot.updatedAt) >= refreshInterval else { return false }
            isRefreshing = true
            return true
        }
        guard shouldRefresh else { return }
        defer { lock.withLock { isRefreshing = false } }

        do {
            let latest = try await provider.fetchLatestRates()
            lock.withLock { storedSnapshot = latest }
            cache.save(latest)
        } catch {
            // Offline or the service is down: keep the last rates we had.
        }
    }

    /// Falls back to the unconverted amount when a rate is missing, which is
    /// fine for totals on screen. Use `convertIfKnown` when moving money.
    func convert(_ amount: Decimal, from sourceCurrencyCode: String, to targetCurrencyCode: String) -> Decimal {
        convertIfKnown(amount, from: sourceCurrencyCode, to: targetCurrencyCode) ?? amount
    }

    /// Nil when either currency has no rate.
    func convertIfKnown(_ amount: Decimal, from sourceCurrencyCode: String, to targetCurrencyCode: String) -> Decimal? {
        let sourceCode = CurrencyPreferences.normalizedCurrencyCode(sourceCurrencyCode)
        let targetCode = CurrencyPreferences.normalizedCurrencyCode(targetCurrencyCode)
        guard sourceCode != targetCode else { return amount }

        let snapshot = self.snapshot
        guard
            let sourceRate = snapshot.ratePerBase(for: sourceCode),
            let targetRate = snapshot.ratePerBase(for: targetCode),
            sourceRate != 0
        else {
            return nil
        }

        return amount / sourceRate * targetRate
    }

    var rateStatusText: String {
        if isUsingBuiltInRates {
            return "Using approximate rates until the app is online."
        }
        let days = max(0, Calendar.current.dateComponents([.day], from: snapshot.updatedAt, to: .now).day ?? 0)
        switch days {
        case 0:
            return "Rates updated today."
        case 1:
            return "Rates updated yesterday."
        default:
            return "Rates updated \(days) days ago."
        }
    }
}
