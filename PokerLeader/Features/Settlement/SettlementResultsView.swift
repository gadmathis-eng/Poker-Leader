import SwiftUI
import SwiftData
import UIKit

struct SettlementResultsView: View {
    let sessionId: UUID
    @Environment(AppRouter.self) private var router
    @Query private var sessions: [SessionModel]
    @AppStorage("playerHandle") private var playerHandle = "@yourname"
    @AppStorage(PaymentProfileStorage.key) private var storedPaymentProfile = ""
    @State private var didCopySettlement = false
    @State private var paymentProfiles: [String: PaymentProfile] = [:]

    private var session: SessionModel? { sessions.first { $0.id == sessionId } }

    var body: some View {
        Group {
            if let session {
                let nets = settlementNets(for: session)
                let payments = settlementPayments(for: session)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        SectionHeader(title: "Results & settlement")
                        Text("Settle the damage")
                            .font(.title2.bold())
                            .foregroundStyle(AppTheme.text)

                        YouOweCard(
                            payments: payments,
                            currencyCode: session.currencyCode,
                            ownHandle: playerHandle,
                            linksFor: { links(for: $0, in: session) }
                        )

                        ForEach(Array(nets.enumerated()), id: \.element.id) { index, net in
                            HStack {
                                Text("\(index + 1)")
                                PlayerAvatarView(initial: net.initial, size: 32)
                                Text(net.name)
                                Spacer()
                                MoneyText(amount: net.net, currencyCode: session.currencyCode)
                            }
                            .foregroundStyle(AppTheme.text)
                            .padding()
                            .background(AppTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                        }

                        SectionHeader(title: "Settlements")

                        ForEach(payments) { payment in
                            SettlementPaymentRow(
                                payment: payment,
                                currencyCode: session.currencyCode,
                                links: links(for: payment, in: session),
                                isMine: SettlementPaymentProfiles.isSamePlayer(payment.fromHandle, playerHandle)
                            )
                        }

                        Text(settlementMessage(for: session))
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(AppTheme.text)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(AppTheme.card)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))

                        HStack(spacing: 12) {
                            Button {
                                copySettlement(for: session)
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: didCopySettlement ? "checkmark" : "doc.on.doc")
                                    Text(didCopySettlement ? "Copied!" : "Copy")
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(didCopySettlement ? AppTheme.positive.opacity(0.2) : AppTheme.card)
                                .foregroundStyle(didCopySettlement ? AppTheme.positive : AppTheme.text)
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                            }

                            ShareLink(
                                item: settlementMessage(for: session),
                                subject: Text("\(session.title) · Pot Master"),
                                message: Text(settlementMessage(for: session))
                            ) {
                                HStack(spacing: 10) {
                                    Image(systemName: "square.and.arrow.up")
                                    Text("Share")
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(AppTheme.card)
                                .foregroundStyle(AppTheme.text)
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                            }
                        }

                        Button(action: router.popToRoot) {
                            Text("Done")
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(AppTheme.positive)
                                .foregroundStyle(AppTheme.contrastText)
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
                        }
                    }
                    .padding()
                }
                .background(AppTheme.background)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: router.popToRoot)
                    }
                }
                .task(id: payments.map(\.id) + [storedPaymentProfile]) {
                    paymentProfiles = await SettlementPaymentProfiles.load(
                        for: payments,
                        ownHandle: playerHandle,
                        ownProfileJSON: storedPaymentProfile
                    )
                }
            } else {
                ContentUnavailableView("Session not found", systemImage: "exclamationmark.circle")
            }
        }
    }

    private func settlementNets(for session: SessionModel) -> [PlayerNet] {
        SettlementService.computeNets(
            players: session.players,
            handles: SettlementService.memberHandles(for: session, preferredHandle: playerHandle)
        )
    }

    private func settlementPayments(for session: SessionModel) -> [SettlementPayment] {
        SettlementService.payments(for: session, nets: settlementNets(for: session))
    }

    private func links(for payment: SettlementPayment, in session: SessionModel) -> [PaymentLink] {
        PaymentLinkBuilder.links(
            for: SettlementPaymentProfiles.profile(for: payment.toHandle, in: paymentProfiles),
            amount: payment.amount,
            currencyCode: session.currencyCode,
            note: session.title
        )
    }

    private func settlementMessage(for session: SessionModel) -> String {
        WhatsAppMessageBuilder.settlementMessage(
            session: session,
            nets: settlementNets(for: session),
            payments: settlementPayments(for: session),
            paymentProfiles: paymentProfiles
        )
    }

    private func copySettlement(for session: SessionModel) {
        UIPasteboard.general.string = settlementMessage(for: session)
        didCopySettlement = true

        Task {
            try? await Task.sleep(for: .seconds(2))
            didCopySettlement = false
        }
    }
}
