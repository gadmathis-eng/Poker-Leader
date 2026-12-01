import SwiftUI

/// What you pay or are owed, then Done takes you off the table.
struct LeaveTableSheet: View {
    let title: String
    let currencyCode: String
    let seats: [SharedTableSeat]
    let hand: SharedTableHand?
    /// The host's table closes for everyone else when they leave.
    let closesTable: Bool
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.playerHandle) private var playerHandle = MemberModel.placeholderHandle
    @AppStorage(SettingsKey.paymentHandles) private var storedPaymentProfile = ""
    @State private var paymentProfiles: [String: PaymentProfile] = [:]

    private var payments: [SettlementPayment] {
        SettlementService.minimumPayments(seats: seats, hand: hand)
    }

    private var isHandInPlay: Bool {
        guard let hand else { return false }
        return !hand.isComplete
    }

    private var involvesYou: Bool {
        payments.contains { payment in
            SettlementPaymentProfiles.isSamePlayer(payment.fromHandle, playerHandle)
                || SettlementPaymentProfiles.isSamePlayer(payment.toHandle, playerHandle)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("You pay or they pay")
                            .font(.title2.bold())
                            .foregroundStyle(AppTheme.text)
                        Text(title)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.muted)
                    }

                    if isHandInPlay {
                        Text("The hand in play is paused. Bets go back to whoever put them in.")
                            .font(.caption)
                            .foregroundStyle(AppTheme.muted)
                    }

                    if involvesYou {
                        YouOweCard(
                            payments: payments,
                            currencyCode: currencyCode,
                            ownHandle: playerHandle,
                            linksFor: links(for:)
                        )
                    } else {
                        Text("You're even. Nobody pays.")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(AppTheme.text)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(AppTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                    }

                    Text(closesTable
                         ? "Done closes this table for everyone and takes you home."
                         : "Done takes you off the table and back home.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)
                }
                .padding()
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: onDone) {
                    Text("Done")
                        .font(.headline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(AppTheme.positive)
                        .foregroundStyle(AppTheme.contrastText)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                }
                .buttonStyle(.plain)
                .padding()
                .background(AppTheme.background)
            }
            .background(AppTheme.background)
            .navigationTitle("Leave table")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task(id: payments.map(\.id) + [storedPaymentProfile]) {
                paymentProfiles = await SettlementPaymentProfiles.load(
                    for: payments,
                    ownHandle: playerHandle,
                    ownProfileJSON: storedPaymentProfile
                )
            }
        }
    }

    private func links(for payment: SettlementPayment) -> [PaymentLink] {
        PaymentLinkBuilder.links(
            for: SettlementPaymentProfiles.profile(for: payment.toHandle, in: paymentProfiles),
            amount: payment.amount,
            currencyCode: currencyCode,
            note: title
        )
    }
}
