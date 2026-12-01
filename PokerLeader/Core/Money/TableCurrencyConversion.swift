import Foundation

enum TableCurrencyConversion {
    static func amountInTableCurrency(
        _ amount: Decimal,
        from sourceCurrencyCode: String,
        to tableCurrencyCode: String,
        using service: ExchangeRateService = .shared
    ) -> Decimal {
        service.convert(amount, from: sourceCurrencyCode, to: tableCurrencyCode)
            .roundedToHundredths
            .clampedToNonNegative
    }

    /// False when either currency has no rate yet, so a buy-in would otherwise
    /// be taken one-for-one into the table's money.
    static func canConvert(
        from sourceCurrencyCode: String,
        to tableCurrencyCode: String,
        using service: ExchangeRateService = .shared
    ) -> Bool {
        service.convertIfKnown(1, from: sourceCurrencyCode, to: tableCurrencyCode) != nil
    }

    static func missingRateMessage(from sourceCurrencyCode: String, to tableCurrencyCode: String) -> String {
        "There's no exchange rate from \(sourceCurrencyCode) to \(tableCurrencyCode) yet. Go online, or put in \(tableCurrencyCode)."
    }
}
