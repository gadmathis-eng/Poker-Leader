import SwiftData
import SwiftUI

struct ProfileGamesDetailView: View {
    let displayName: String
    let preferredCurrencyCode: String

    @Query private var circles: [CircleModel]

    private var currentUserMemberIds: Set<UUID> {
        Set(circles.flatMap(\.members).filter(\.isCurrentUser).map(\.id))
    }

    private var playerSessionResults: [PlayerSessionStats.Result] {
        PlayerSessionStats.results(
            circles: circles,
            memberIds: currentUserMemberIds,
            displayName: displayName,
            preferredCurrencyCode: preferredCurrencyCode
        )
    }

    private var sessionsWon: Int {
        playerSessionResults.filter { $0.convertedNet > 0 }.count
    }

    private var sessionsLost: Int {
        playerSessionResults.filter { $0.convertedNet <= 0 }.count
    }

    private var biggestWin: Decimal {
        PlayerSessionStats.bestNightAmount(in: playerSessionResults)
    }

    private var lastGame: Decimal {
        playerSessionResults.first?.convertedNet ?? 0
    }

    private var biggestWinHighlight: PlayerSessionHighlight? {
        PlayerSessionStats.bestNight(in: playerSessionResults)
    }

    private var lastGameHighlight: PlayerSessionHighlight? {
        PlayerSessionStats.lastGame(in: playerSessionResults)
    }

    private var opponentName: String {
        var counts: [String: Int] = [:]
        let memberIds = currentUserMemberIds

        for item in playerSessionResults {
            for player in item.session.players {
                if let memberId = player.memberId, memberIds.contains(memberId) {
                    continue
                }
                if player.displayName == displayName {
                    continue
                }
                counts[player.displayName, default: 0] += 1
            }
        }

        return counts.max { $0.value < $1.value }?.key ?? "Losses"
    }

    private var winShare: CGFloat {
        let total = sessionsWon + sessionsLost
        guard total > 0 else { return 0.5 }
        return CGFloat(sessionsWon) / CGFloat(total)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                sessionsWonCard

                HStack(spacing: 20) {
                    detailStatCardLink(
                        title: "BIGGEST WIN",
                        value: MoneyFormatting.format(biggestWin, currencyCode: preferredCurrencyCode),
                        highlight: biggestWinHighlight
                    )
                    detailStatCardLink(
                        title: "LAST GAME",
                        value: MoneyFormatting.format(lastGame, currencyCode: preferredCurrencyCode),
                        highlight: lastGameHighlight
                    )
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 28)
        }
        .background(AppTheme.background)
        .navigationTitle("Games")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var sessionsWonCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Sessions won")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AppTheme.text)

                Spacer()

                Text("\(sessionsWon) - \(sessionsLost)")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(AppTheme.muted)
            }

            GeometryReader { proxy in
                let greenWidth = max(proxy.size.width * winShare - 3, 0)
                let redWidth = max(proxy.size.width * (1 - winShare) - 3, 0)

                HStack(spacing: 6) {
                    Capsule()
                        .fill(AppTheme.positive)
                        .frame(width: greenWidth)
                    Capsule()
                        .fill(AppTheme.negative)
                        .frame(width: redWidth)
                }
            }
            .frame(height: 20)

            HStack {
                Text("\(displayName) \(sessionsWon)")
                Spacer()
                Text("\(opponentName) \(sessionsLost)")
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AppTheme.muted)
        }
        .padding(28)
        .background(AppTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: 1)
        )
    }

    private func detailStatCardLink(
        title: String,
        value: String,
        highlight: PlayerSessionHighlight?
    ) -> some View {
        Group {
            if let highlight {
                NavigationLink {
                    HistorySessionDetailView(session: highlight.session, circle: highlight.circle)
                } label: {
                    detailStatCard(title: title, value: value)
                }
                .buttonStyle(.plain)
            } else {
                detailStatCard(title: title, value: value)
            }
        }
    }

    private func detailStatCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.caption.weight(.heavy))
                .tracking(2)
                .foregroundStyle(AppTheme.muted)

            Text(value)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .foregroundStyle(value.hasPrefix("-") ? AppTheme.negative : AppTheme.positive)
        }
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
        .padding(24)
        .background(AppTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(AppTheme.cardBorder, lineWidth: 1)
        )
    }
}
