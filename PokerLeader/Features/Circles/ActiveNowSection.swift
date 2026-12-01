import SwiftUI
import SwiftData

/// Games, circles, and sessions you still have. Circles removed in Edit Circles
/// stay off this list, and so do tables you never joined.
struct ActiveNowSection: View {
    /// The circles still on the home screen, after Edit Circles.
    let circles: [CircleModel]

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @AppStorage(SettingsKey.displayName) private var displayName = MemberModel.placeholderName
    @AppStorage(SettingsKey.personalBuyInCurrencyCode) private var personalBuyInCurrencyCode = CurrencyPreferences.defaultCurrencyCode
    @AppStorage(SettingsKey.personalBuyInAmount) private var personalBuyInAmountString = ""
    @AppStorage(SettingsKey.activeTableInviteCode) private var activeInviteCode = ""

    @Query(sort: \SessionModel.startedAt, order: .reverse) private var sessions: [SessionModel]
    @Query(sort: \OpenTableModel.updatedAt, order: .reverse) private var localTables: [OpenTableModel]

    @State private var busyKey: String?
    @State private var actionError: String?
    @State private var buyInRequest: TableBuyInRequest?

    private var repo: TableRepository { TableRepository(context: context) }
    private var sessionRepo: SessionRepository { SessionRepository(context: context) }

    /// Same circles as the home list, minus any removed in Edit Circles.
    private var ownedCircleIds: Set<UUID> {
        Set(circles.map(\.id)).subtracting(DeletedCirclesStore.deletedIds)
    }

    private var activeSessions: [SessionModel] {
        let owned = ownedCircleIds
        return sessions
            .filter { session in
                guard let circleId = session.circle?.id else { return false }
                return session.status != .settled && owned.contains(circleId)
            }
            .sorted { lhs, rhs in
                let left = statusRank(lhs.status)
                let right = statusRank(rhs.status)
                if left != right { return left < right }
                return lhs.startedAt > rhs.startedAt
            }
    }

    private func activeCircles(for activeSessions: [SessionModel]) -> [CircleModel] {
        let ids = Set(activeSessions.compactMap { $0.circle?.id })
        let owned = ownedCircleIds
        return CircleOrderStore.ordered(circles).filter { owned.contains($0.id) && ids.contains($0.id) }
    }

    /// Only the table you are at right now. Older tables stay under "Your other
    /// tables" on the Table tab.
    private var tableItems: [ActiveTableItem] {
        guard !activeInviteCode.isEmpty else { return [] }
        let code = TableInviteDeepLink.normalizedCode(activeInviteCode)
        return localTables
            .filter { TableInviteDeepLink.normalizedCode($0.inviteCode) == code }
            .map { ActiveTableItem(local: $0, playerKey: repo.localPlayerKey) }
    }

    var body: some View {
        let activeSessions = self.activeSessions
        let activeCircles = self.activeCircles(for: activeSessions)
        let tableItems = self.tableItems

        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Active now")

            if activeSessions.isEmpty && activeCircles.isEmpty && tableItems.isEmpty {
                Text("Nothing live right now. Sessions and tables you start or join show up here.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
            } else {
                if !activeSessions.isEmpty {
                    groupHeader("Sessions")
                    ForEach(activeSessions) { session in
                        sessionCard(session)
                    }
                }

                if !activeCircles.isEmpty {
                    groupHeader("Circles")
                    ForEach(activeCircles) { circle in
                        circleCard(circle, session: activeSessions.first { $0.circle?.id == circle.id })
                    }
                }

                if !tableItems.isEmpty {
                    groupHeader("Games")
                    ForEach(tableItems) { item in
                        tableCard(item)
                    }
                }
            }

            if let actionError {
                Text(actionError)
                    .font(.caption)
                    .foregroundStyle(AppTheme.negative)
            }
        }
        .padding(.horizontal)
        .sheet(item: $buyInRequest) { request in
            JoinBuyInSheet(
                hostName: request.hostName,
                tableCurrencyCode: request.tableCurrencyCode,
                initialPayInCurrencyCode: personalBuyInCurrencyCode,
                initialAmount: 0,
                onConfirm: { amount, currencyCode in
                    Task { await playAfterBuyIn(request, amount: amount, currencyCode: currencyCode) }
                }
            )
            .presentationDetents([.height(640)])
            .presentationDragIndicator(.hidden)
        }
    }

    private func groupHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppTheme.text)
    }

    private func sessionCard(_ session: SessionModel) -> some View {
        let circleName = session.circle?.name ?? "Circle"
        let title = session.circle.map { session.displayTitle(in: $0) } ?? session.title
        let players = session.players.count
        let playerText = players == 1 ? "1 player" : "\(players) players"
        return card(
            initial: String(title.prefix(1)),
            title: title,
            subtitle: "\(statusLabel(session.status)) · \(circleName) · \(playerText) · \(session.currencyCode)",
            primaryTitle: primaryTitle(for: session),
            secondaryTitle: secondaryTitle(for: session),
            primaryDisabled: false,
            secondaryDisabled: false,
            primaryAction: { play(session) },
            secondaryAction: { edit(session) }
        )
    }

    private func circleCard(_ circle: CircleModel, session: SessionModel?) -> some View {
        let detail = session.map { "\($0.displayTitle(in: circle)) · \(statusLabel($0.status))" }
            ?? "\(circle.memberCount) members"
        return card(
            initial: String(circle.name.prefix(1)),
            title: circle.name,
            subtitle: detail,
            primaryTitle: "Play",
            secondaryTitle: "Edit",
            primaryDisabled: false,
            secondaryDisabled: false,
            primaryAction: { play(circle) },
            secondaryAction: { edit(circle) }
        )
    }

    private func tableCard(_ item: ActiveTableItem) -> some View {
        let status = item.isStarted ? "Playing" : "Waiting"
        let role = item.isLocalHost ? "You host" : item.hostName
        return card(
            initial: String(item.hostName.prefix(1)),
            title: item.title,
            subtitle: "\(status) · \(item.seatedCount)/\(SharedTableSeating.seatCount) seated · \(item.currencyCode) · \(role)",
            primaryTitle: item.primaryTitle,
            secondaryTitle: "Edit",
            primaryDisabled: item.isFull || busyKey == item.inviteCode,
            secondaryDisabled: item.isFull || busyKey == item.inviteCode,
            primaryAction: { Task { await play(item) } },
            secondaryAction: { Task { await edit(item) } }
        )
    }

    private func card(
        initial: String,
        title: String,
        subtitle: String,
        primaryTitle: String,
        secondaryTitle: String,
        primaryDisabled: Bool,
        secondaryDisabled: Bool,
        primaryAction: @escaping () -> Void,
        secondaryAction: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PlayerAvatarView(initial: initial.uppercased(), size: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                actionButton(primaryTitle, filled: true, disabled: primaryDisabled, action: primaryAction)
                actionButton(secondaryTitle, filled: false, disabled: secondaryDisabled, action: secondaryAction)
            }
        }
        .cardSurface()
    }

    private func actionButton(
        _ title: String,
        filled: Bool,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(buttonBackground(filled: filled, disabled: disabled))
                .foregroundStyle(buttonForeground(filled: filled, disabled: disabled))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }

    private func buttonBackground(filled: Bool, disabled: Bool) -> Color {
        if disabled || !filled { return AppTheme.background }
        return AppTheme.positive
    }

    private func buttonForeground(filled: Bool, disabled: Bool) -> Color {
        if disabled { return AppTheme.muted }
        return filled ? AppTheme.contrastText : AppTheme.text
    }

    private func play(_ session: SessionModel) {
        guard let circle = session.circle else { return }
        router.selectedCircleId = circle.id
        switch session.status {
        case .setup:
            sessionRepo.start(session: session)
            router.push(.liveTable(session.id))
        case .live:
            router.push(.liveTable(session.id))
        case .finalizing:
            router.push(.finalStacks(session.id))
        case .settled:
            break
        }
    }

    private func edit(_ session: SessionModel) {
        guard let circle = session.circle else { return }
        router.selectedCircleId = circle.id
        switch session.status {
        case .setup:
            router.push(.newSession(circle.id))
        case .live:
            router.push(.circleDetail(circle.id))
        case .finalizing:
            router.push(.circleDetail(circle.id))
        case .settled:
            break
        }
    }

    private func play(_ circle: CircleModel) {
        if let session = primarySession(in: circle) {
            play(session)
            return
        }
        router.selectedCircleId = circle.id
        router.push(.newSession(circle.id))
    }

    private func edit(_ circle: CircleModel) {
        router.selectedCircleId = circle.id
        router.push(.circleDetail(circle.id))
    }

    private func play(_ item: ActiveTableItem) async {
        if item.needsBuyIn {
            buyInRequest = TableBuyInRequest(
                inviteCode: item.inviteCode,
                hostName: item.hostName,
                tableCurrencyCode: item.currencyCode,
                localTableId: item.localId
            )
            return
        }

        let amount = item.seatedAmount ?? personalBuyInAmount ?? 0
        let currency = item.seatedAmount == nil ? personalBuyInCurrencyCode : item.currencyCode
        await openTable(item, amount: amount, buyInCurrencyCode: currency)
    }

    private func edit(_ item: ActiveTableItem) async {
        actionError = nil
        busyKey = item.inviteCode
        defer { busyKey = nil }

        do {
            let table = try await resolvedTable(for: item)
            router.push(.editTable(table.id))
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func playAfterBuyIn(_ request: TableBuyInRequest, amount: Decimal, currencyCode: String) async {
        let payIn = CurrencyPreferences.isValidCurrencyCode(currencyCode)
            ? CurrencyPreferences.normalizedCurrencyCode(currencyCode)
            : request.tableCurrencyCode
        personalBuyInCurrencyCode = payIn
        personalBuyInAmountString = NSDecimalNumber(decimal: amount).stringValue

        let item = tableItems.first { $0.inviteCode == request.inviteCode }
            ?? ActiveTableItem(
                inviteCode: request.inviteCode,
                title: request.hostName,
                hostName: request.hostName,
                currencyCode: request.tableCurrencyCode,
                seatedCount: 0,
                isStarted: false,
                isSeated: false,
                isFull: false,
                isLocalHost: false,
                localId: request.localTableId,
                seatedAmount: nil
            )
        await openTable(item, amount: amount, buyInCurrencyCode: payIn)
    }

    private func openTable(_ item: ActiveTableItem, amount: Decimal, buyInCurrencyCode: String) async {
        actionError = nil
        busyKey = item.inviteCode
        defer { busyKey = nil }

        do {
            let table = try await resolvedTable(for: item)
            router.push(
                .playTable(
                    amount: NSDecimalNumber(decimal: amount).stringValue,
                    buyInCurrencyCode: buyInCurrencyCode,
                    sessionCurrencyCode: table.sessionCurrencyCode
                )
            )
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func resolvedTable(for item: ActiveTableItem) async throws -> OpenTableModel {
        if let localId = item.localId, let table = try repo.fetch(id: localId) {
            repo.makeActive(table)
            return table
        }
        return try await repo.join(inviteCode: item.inviteCode, displayName: displayName)
    }

    private func primarySession(in circle: CircleModel) -> SessionModel? {
        activeSessions.first { $0.circle?.id == circle.id }
    }

    private func primaryTitle(for session: SessionModel) -> String {
        switch session.status {
        case .setup, .live: "Play"
        case .finalizing: "Results"
        case .settled: "Play"
        }
    }

    private func secondaryTitle(for session: SessionModel) -> String {
        session.status == .setup ? "Edit" : "Circle"
    }

    private func statusLabel(_ status: SessionStatus) -> String {
        switch status {
        case .setup: "Setting up"
        case .live: "Live"
        case .finalizing: "Entering results"
        case .settled: "Settled"
        }
    }

    private func statusRank(_ status: SessionStatus) -> Int {
        switch status {
        case .live: 0
        case .finalizing: 1
        case .setup: 2
        case .settled: 3
        }
    }

    private var personalBuyInAmount: Decimal? {
        guard !personalBuyInAmountString.isEmpty else { return nil }
        return Decimal(string: personalBuyInAmountString)?.clampedToNonNegative
    }
}

private struct ActiveTableItem: Identifiable {
    let inviteCode: String
    let title: String
    let hostName: String
    let currencyCode: String
    let seatedCount: Int
    let isStarted: Bool
    let isSeated: Bool
    let isFull: Bool
    let isLocalHost: Bool
    let localId: UUID?
    let seatedAmount: Decimal?

    var id: String { inviteCode }

    var primaryTitle: String {
        if isFull { return "Full" }
        if isLocalHost || isSeated { return "Play" }
        return "Join"
    }

    /// A guest who has not sat down has to say how much they are putting in.
    var needsBuyIn: Bool {
        !isLocalHost && !isSeated && (seatedAmount ?? 0) == 0
    }

    init(
        inviteCode: String,
        title: String,
        hostName: String,
        currencyCode: String,
        seatedCount: Int,
        isStarted: Bool,
        isSeated: Bool,
        isFull: Bool,
        isLocalHost: Bool,
        localId: UUID?,
        seatedAmount: Decimal?
    ) {
        self.inviteCode = inviteCode
        self.title = title
        self.hostName = hostName
        self.currencyCode = currencyCode
        self.seatedCount = seatedCount
        self.isStarted = isStarted
        self.isSeated = isSeated
        self.isFull = isFull
        self.isLocalHost = isLocalHost
        self.localId = localId
        self.seatedAmount = seatedAmount
    }

    init(local table: OpenTableModel, playerKey: String) {
        let seat = table.seat(forPlayerKey: playerKey)
        let seated = seat != nil
        let count = table.seats.count
        self.init(
            inviteCode: table.inviteCode,
            title: table.displayTitle,
            hostName: table.hostDisplayName,
            currencyCode: table.sessionCurrencyCode,
            seatedCount: count,
            isStarted: table.isStarted,
            isSeated: seated,
            isFull: !seated && count >= SharedTableSeating.seatCount,
            isLocalHost: table.isHostLocally,
            localId: table.id,
            seatedAmount: seat?.boughtInDecimal
        )
    }
}

private struct TableBuyInRequest: Identifiable {
    let inviteCode: String
    let hostName: String
    let tableCurrencyCode: String
    let localTableId: UUID?

    var id: String { inviteCode }
}

struct EditTableDestination: View {
    let tableId: UUID

    @Query private var tables: [OpenTableModel]

    private var table: OpenTableModel? { tables.first }

    init(tableId: UUID) {
        self.tableId = tableId
        _tables = Query(filter: #Predicate<OpenTableModel> { $0.id == tableId })
    }

    var body: some View {
        if let table {
            EditTableView(table: table)
        } else {
            ContentUnavailableView("Table not found", systemImage: "table.furniture")
        }
    }
}
