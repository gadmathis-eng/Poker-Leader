import SwiftUI
import SwiftData

/// Live tables hosted by people in your circles. Tapping one joins it the same
/// way a shared code does. Shows nothing until there is a table to join.
struct LiveTablesSection: View {
    /// Left out of the list, for the table already shown on the screen.
    var excludingInviteCode: String?

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var authManager = SupabaseAuthManager.shared
    @State private var tables: [CloudOpenTableSnapshot] = []

    private var repo: TableRepository { TableRepository(context: context) }

    private var visibleTables: [CloudOpenTableSnapshot] {
        tables.filter { $0.inviteCode != excludingInviteCode }
    }

    var body: some View {
        Group {
            if !visibleTables.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Live in your circles")
                    ForEach(visibleTables, id: \.inviteCode) { table in
                        row(for: table)
                    }
                }
                .padding(.horizontal)
            }
        }
        .task(id: authManager.isSignedIn) {
            await load()
        }
    }

    private func row(for table: CloudOpenTableSnapshot) -> some View {
        let isSeated = table.seats.contains { $0.playerKey == repo.localPlayerKey }
        let isFull = !isSeated && table.seats.count >= SharedTableSeating.seatCount

        return HStack(spacing: 12) {
            PlayerAvatarView(initial: String(table.hostDisplayName.prefix(1)).uppercased(), size: 36)

            VStack(alignment: .leading, spacing: 3) {
                Text("\(table.hostDisplayName)'s table")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.text)
                    .lineLimit(1)
                Text(summary(for: table))
                    .font(.caption)
                    .foregroundStyle(AppTheme.muted)
            }

            Spacer(minLength: 0)

            Button {
                router.pendingTableInviteCode = table.inviteCode
            } label: {
                Text(isSeated ? "Open" : isFull ? "Full" : "Join")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(isFull ? AppTheme.background : AppTheme.positive)
                    .foregroundStyle(isFull ? AppTheme.muted : AppTheme.contrastText)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isFull)
            .accessibilityLabel(isFull ? "Table full" : "Join \(table.hostDisplayName)'s table")
        }
        .cardSurface()
    }

    private func summary(for table: CloudOpenTableSnapshot) -> String {
        let status = table.isStarted ? "Playing" : "Waiting"
        return "\(status) · \(table.seats.count)/\(SharedTableSeating.seatCount) seated · \(table.sessionCurrencyCode)"
    }

    private func load() async {
        tables = (try? await repo.circleLiveTables()) ?? []
    }
}
