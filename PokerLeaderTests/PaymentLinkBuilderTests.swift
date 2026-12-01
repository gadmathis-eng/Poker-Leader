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

    func testOptionsFilterByCurrencyAndPutPreferredFirst() {
        let profile = PaymentProfile(
            handles: [.paypal: "sam", .venmo: "sam", .monzo: "sam", .revolut: "sam"],
            preferred: .revolut
        )

        XCTAssertEqual(PaymentLinkBuilder.options(for: profile, currencyCode: "GBP"), [.revolut, .paypal, .monzo])
        XCTAssertEqual(PaymentLinkBuilder.options(for: profile, currencyCode: "USD"), [.revolut, .paypal, .venmo])
        XCTAssertEqual(PaymentLinkBuilder.options(for: profile, currencyCode: "EUR"), [.revolut, .paypal])
        XCTAssertTrue(PaymentLinkBuilder.options(for: nil, currencyCode: "GBP").isEmpty)
    }

    func testPayPalComesFirstWhenNoDefaultIsPicked() {
        let profile = PaymentProfile(handles: [.venmo: "sam", .cashapp: "sam", .paypal: "sam"])
        XCTAssertEqual(PaymentLinkBuilder.options(for: profile, currencyCode: "USD"), [.paypal, .venmo, .cashapp])
    }

    func testPreferredIsIgnoredWhenItDoesNotSupportTheCurrency() {
        let profile = PaymentProfile(handles: [.paypal: "sam", .venmo: "sam"], preferred: .venmo)
        XCTAssertEqual(PaymentLinkBuilder.options(for: profile, currencyCode: "GBP"), [.paypal])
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
