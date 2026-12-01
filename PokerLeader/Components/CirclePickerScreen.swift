import SwiftUI
import SwiftData

/// A tab that lists every circle and opens a sheet for the one you pick.
struct CirclePickerScreen<Detail: View>: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let emptyTitle: String
    let emptySystemImage: String
    @ViewBuilder let detail: (CircleModel) -> Detail

    @Environment(AppRouter.self) private var router
    @AppStorage(SettingsKey.playerHandle) private var playerHandle = MemberModel.placeholderHandle
    @Query(sort: \CircleModel.name) private var circles: [CircleModel]
    @State private var selectedCircle: CircleModel?

    private var orderedCircles: [CircleModel] {
        CircleOrderStore.ordered(circles)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionHeader(title: eyebrow)
                        Text(title)
                            .font(.largeTitle.bold())
                            .foregroundStyle(AppTheme.text)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(AppTheme.muted)
                    }
                    .padding(.horizontal)

                    if orderedCircles.isEmpty {
                        ContentUnavailableView(emptyTitle, systemImage: emptySystemImage)
                            .padding(.top, 40)
                    } else {
                        ForEach(orderedCircles) { circle in
                            Button {
                                selectedCircle = circle
                            } label: {
                                row(for: circle)
                            }
                            .buttonStyle(PressableButtonStyle())
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.vertical)
            }
            .background(AppTheme.background)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selectedCircle) { circle in
                detail(circle)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func row(for circle: CircleModel) -> some View {
        let meId = router.currentUserMemberId ?? circle.members.first(where: \.isCurrentUser)?.id
        let me = circle.members.first { $0.id == meId }
        let leader = LeaderboardService.entries(for: circle, currentUserMemberId: meId).first

        return CirclePickerRow(
            circle: circle,
            yourNet: LeaderboardService.yourNet(in: circle, memberId: meId),
            currentUserLabel: me?.displayName(preferredHandle: playerHandle) ?? MemberModel.normalizedHandle(playerHandle) ?? MemberModel.placeholderName,
            leaderName: leader?.name,
            leaderNet: leader?.totalNet,
            memberInitials: circle.members.map(\.initial),
            lastPlayedText: RelativeDateFormatting.playedAgo(from: circle.lastPlayedAt)
        )
    }
}
