import Foundation

enum WhatsAppMessageBuilder {
    static func settlementMessage(
        session: SessionModel,
        nets: [PlayerNet],
        payments: [SettlementPayment],
        paymentProfiles: [String: PaymentProfile] = [:]
    ) -> String {
        tableSettlementMessage(
            title: session.title,
            currencyCode: session.currencyCode,
            nets: nets,
            payments: payments,
            paymentProfiles: paymentProfiles
        )
    }

    /// `paymentProfiles` is keyed by `PaymentLinkBuilder.profileKey(for:)`.
    static func tableSettlementMessage(
        title: String,
        currencyCode: String,
        nets: [PlayerNet],
        payments: [SettlementPayment],
        paymentProfiles: [String: PaymentProfile] = [:]
    ) -> String {
        var lines = ["♠ \(title) — Who owes who", ""]
        for net in nets {
            lines.append("\(net.name) \(MoneyFormatting.format(net.net, currencyCode: currencyCode))")
        }
        lines.append("")
        if payments.isEmpty {
            lines.append("Nobody owes anybody")
        } else {
            lines.append("Who owes who")
            for payment in payments {
                lines.append(
                    "\(payment.fromName) owes \(payment.toName) \(MoneyFormatting.plain(payment.amount, currencyCode: currencyCode))"
                )
                let profile = PaymentLinkBuilder.profileKey(for: payment.toHandle).flatMap { paymentProfiles[$0] }
                if let link = PaymentLinkBuilder.links(
                    for: profile,
                    amount: payment.amount,
                    currencyCode: currencyCode,
                    note: title
                ).first {
                    let converted = link.isConverted ? " (\(link.amountText) on \(link.provider.displayName))" : ""
                    lines.append("   Pay: \(link.displayText)\(converted)")
                }
            }
        }
        return lines.joined(separator: "\n")
    }
}
