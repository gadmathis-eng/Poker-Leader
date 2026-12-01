import XCTest
@testable import PokerLeader

final class PaymentLinkBuilderTests: XCTestCase {
    func testLinkFormats() {
        XCTAssertEqual(
            PaymentLinkBuilder.url(provider: .paypal, handle: "sam", amount: 12.5, currencyCode: "gbp")?.absoluteString,
            "https://paypal.me/sam/12.50GBP"
        )
        XCTAssertEqual(
            PaymentLinkBuilder.url(provider: .venmo, handle: "sam-k", amount: 8, currencyCode: "USD", note: "Friday night")?.absoluteString,
            "https://venmo.com/sam-k?txn=pay&amount=8.00&note=Friday%20night"
        )
        XCTAssertEqual(
            PaymentLinkBuilder.url(provider: .revolut, handle: "samk", amount: 8, currencyCode: "EUR")?.absoluteString,
            "https://revolut.me/samk"
        )
        XCTAssertEqual(
            PaymentLinkBuilder.url(provider: .monzo, handle: "samk", amount: 3.333, currencyCode: "GBP", note: "Poker")?.absoluteString,
            "https://monzo.me/samk/3.33?d=Poker"
        )
        XCTAssertEqual(
            PaymentLinkBuilder.url(provider: .cashapp, handle: "$samk", amount: 20, currencyCode: "USD")?.absoluteString,
            "https://cash.app/$samk/20.00"
        )
    }

    func testNormalizeStripsPrefixesAndURLs() {
        XCTAssertEqual(PaymentProvider.venmo.normalize("@sam-k "), "sam-k")
        XCTAssertEqual(PaymentProvider.cashapp.normalize("$samk"), "samk")
        XCTAssertEqual(PaymentProvider.paypal.normalize("https://www.paypal.me/Sam/10GBP"), "Sam")
        XCTAssertEqual(PaymentProvider.paypal.normalize("paypal.me/sam"), "sam")
        XCTAssertEqual(PaymentProvider.venmo.normalize("https://account.venmo.com/u/sam-k"), "sam-k")
        XCTAssertEqual(PaymentProvider.revolut.normalize("revolut.me/samk?amount=1"), "samk")
        XCTAssertNil(PaymentProvider.monzo.normalize("   "))
        XCTAssertNil(PaymentProvider.monzo.normalize("@"))
    }

    /// 1 USD = 0.80 GBP; nothing else has a rate.
    private let fixedRates: PaymentLinkBuilder.Converter = { amount, from, to in
        let perUSD: [String: Decimal] = ["USD": 1, "GBP": 0.8]
        guard let fromRate = perUSD[from], let toRate = perUSD[to] else { return nil }
        return amount / fromRate * toRate
    }

    func testOptionsPutPreferredFirst() {
        let profile = PaymentProfile(
            handles: [.paypal: "sam", .venmo: "sam", .monzo: "sam", .revolut: "sam"],
            preferred: .revolut
        )

        XCTAssertEqual(PaymentLinkBuilder.options(for: profile), [.revolut, .paypal, .venmo, .monzo])
        XCTAssertTrue(PaymentLinkBuilder.options(for: nil).isEmpty)
    }

    func testPayPalComesFirstWhenNoDefaultIsPicked() {
        let profile = PaymentProfile(handles: [.venmo: "sam", .cashapp: "sam", .paypal: "sam"])
        XCTAssertEqual(PaymentLinkBuilder.options(for: profile), [.paypal, .venmo, .cashapp])
    }

    func testPoundsAreConvertedToDollarsForVenmo() throws {
        let profile = PaymentProfile(handles: [.venmo: "sam", .paypal: "sam"], preferred: .venmo)
        let links = PaymentLinkBuilder.links(for: profile, amount: 20, currencyCode: "gbp", note: "Poker", convert: fixedRates)

        let venmo = try XCTUnwrap(links.first)
        XCTAssertEqual(venmo.provider, .venmo)
        XCTAssertEqual(venmo.currencyCode, "USD")
        XCTAssertEqual(venmo.amount, 25)
        XCTAssertTrue(venmo.isConverted)
        XCTAssertEqual(venmo.url.absoluteString, "https://venmo.com/sam?txn=pay&amount=25.00&note=Poker")

        let paypal = try XCTUnwrap(links.last)
        XCTAssertEqual(paypal.provider, .paypal)
        XCTAssertEqual(paypal.currencyCode, "GBP")
        XCTAssertEqual(paypal.amount, 20)
        XCTAssertFalse(paypal.isConverted)
    }

    func testDollarsAreConvertedToPoundsForMonzo() throws {
        let profile = PaymentProfile(handles: [.monzo: "sam"])
        let link = try XCTUnwrap(
            PaymentLinkBuilder.links(for: profile, amount: 10, currencyCode: "USD", note: "Poker", convert: fixedRates).first
        )
        XCTAssertEqual(link.currencyCode, "GBP")
        XCTAssertEqual(link.url.absoluteString, "https://monzo.me/sam/8.00?d=Poker")
    }

    func testProviderIsLeftOutWhenThereIsNoRate() {
        let profile = PaymentProfile(handles: [.venmo: "sam", .paypal: "sam"], preferred: .venmo)
        let links = PaymentLinkBuilder.links(for: profile, amount: 2000, currencyCode: "JPY", convert: fixedRates)
        XCTAssertEqual(links.map(\.provider), [.paypal])
        XCTAssertEqual(links.first?.currencyCode, "JPY")
    }

    func testAmountAlwaysUsesADotWithTwoDecimals() {
        XCTAssertEqual(PaymentLinkBuilder.amountString(1234.5), "1234.50")
        XCTAssertEqual(PaymentLinkBuilder.amountString(0.005), "0.01")
        XCTAssertEqual(PaymentLinkBuilder.amountString(-5), "0.00")
    }

    func testProfileDropsEmptyHandlesAndRoundTripsThroughJSON() throws {
        let profile = PaymentProfile(handles: [.paypal: "@sam", .venmo: "  "], preferred: .venmo)
        XCTAssertEqual(profile.handles, [.paypal: "sam"])
        XCTAssertNil(profile.preferred)

        let data = try JSONEncoder().encode(profile)
        XCTAssertEqual(try JSONDecoder().decode(PaymentProfile.self, from: data), profile)
    }

    func testProfileKeyMatchesHandleLower() {
        XCTAssertEqual(PaymentLinkBuilder.profileKey(for: "Sam"), "@sam")
        XCTAssertEqual(PaymentLinkBuilder.profileKey(for: "@Sam"), "@sam")
        XCTAssertNil(PaymentLinkBuilder.profileKey(for: "@yourname"))
        XCTAssertNil(PaymentLinkBuilder.profileKey(for: nil))
    }
}
