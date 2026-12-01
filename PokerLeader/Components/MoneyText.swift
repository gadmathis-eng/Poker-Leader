import SwiftUI

struct MoneyText: View {
    let amount: Decimal
    var currencyCode: String = "GBP"
    var showSign: Bool = true
    var font: Font = .system(.body, design: .rounded).weight(.semibold)

    var body: some View {
        Text(showSign ? MoneyFormatting.format(amount, currencyCode: currencyCode) : MoneyFormatting.plain(amount, currencyCode: currencyCode))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(amount >= 0 ? AppTheme.positive : AppTheme.negative)
    }
}
