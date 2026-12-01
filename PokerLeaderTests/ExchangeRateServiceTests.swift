import XCTest
@testable import PokerLeader

final class ExchangeRateServiceTests: XCTestCase {
    @MainActor
    func testConvertsBetweenNonBaseCurrencies() {
        let defaults = isolatedDefaults()
        let snapshot = ExchangeRateSnapshot(
            ratesPerBase: ["USD": 1, "GBP": 0.8, "ILS": 4],
            updatedAt: .now
        )
        ExchangeRateCache(defaults: defaults).save(snapshot)
        let service = ExchangeRateService(
            provider: StubExchangeRateProvider(snapshot: snapshot),
            cache: ExchangeRateCache(defaults: defaults)
        )

        XCTAssertEqual(service.convert(10, from: "GBP", to: "ILS"), 50)
    }

    @MainActor
    func testUsesCachedRatesWhenAvailable() {
        let defaults = isolatedDefaults()
        let cachedSnapshot = ExchangeRateSnapshot(
            ratesPerBase: ["USD": 1, "GBP": 0.5, "EUR": 2],
            updatedAt: .now
        )
        ExchangeRateCache(defaults: defaults).save(cachedSnapshot)

        let service = ExchangeRateService(
            provider: StubExchangeRateProvider(snapshot: ExchangeRateSnapshot(ratesPerBase: ["USD": 1], updatedAt: .now)),
            cache: ExchangeRateCache(defaults: defaults)
        )

        XCTAssertEqual(service.convert(10, from: "GBP", to: "EUR"), 40)
    }

    func testParsesLiveRatesResponse() throws {
        let json = """
        {"result":"success","base_code":"USD","time_last_update_unix":1764547201,
         "rates":{"USD":1,"GBP":0.79,"EUR":0.861}}
        """
        let snapshot = try LiveExchangeRateProvider.parse(Data(json.utf8))

        XCTAssertEqual(snapshot.baseCurrencyCode, "USD")
        XCTAssertEqual(snapshot.ratePerBase(for: "GBP"), Decimal(string: "0.79"))
        XCTAssertEqual(snapshot.ratePerBase(for: "eur"), Decimal(string: "0.861"))
        XCTAssertEqual(snapshot.updatedAt, Date(timeIntervalSince1970: 1764547201))
    }

    func testRejectsAnErrorResponse() {
        let json = #"{"result":"error","base_code":"USD","time_last_update_unix":0,"rates":{}}"#
        XCTAssertThrowsError(try LiveExchangeRateProvider.parse(Data(json.utf8)))
    }

    @MainActor
    func testFirstLaunchFetchesInsteadOfTrustingBuiltInRates() async {
        let live = ExchangeRateSnapshot(ratesPerBase: ["USD": 1, "GBP": 0.5], updatedAt: .now)
        let service = ExchangeRateService(
            provider: StubExchangeRateProvider(snapshot: live),
            cache: ExchangeRateCache(defaults: isolatedDefaults())
        )
        XCTAssertTrue(service.isUsingBuiltInRates)

        await service.refreshIfNeeded()

        XCTAssertFalse(service.isUsingBuiltInRates)
        XCTAssertEqual(service.convert(10, from: "USD", to: "GBP"), 5)
    }

    @MainActor
    func testKeepsLastRatesWhenOffline() async {
        let defaults = isolatedDefaults()
        let saved = ExchangeRateSnapshot(ratesPerBase: ["USD": 1, "GBP": 0.5], updatedAt: .distantPast.addingTimeInterval(1))
        ExchangeRateCache(defaults: defaults).save(saved)
        let service = ExchangeRateService(provider: FailingExchangeRateProvider(), cache: ExchangeRateCache(defaults: defaults))

        await service.refreshIfNeeded()

        XCTAssertEqual(service.convert(10, from: "USD", to: "GBP"), 5)
    }

    private func isolatedDefaults() -> UserDefaults {
        let suiteName = "ExchangeRateServiceTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}

private struct StubExchangeRateProvider: ExchangeRateProvider {
    let snapshot: ExchangeRateSnapshot

    func fetchLatestRates() async throws -> ExchangeRateSnapshot {
        snapshot
    }
}

private struct FailingExchangeRateProvider: ExchangeRateProvider {
    func fetchLatestRates() async throws -> ExchangeRateSnapshot {
        throw URLError(.notConnectedToInternet)
    }
}
