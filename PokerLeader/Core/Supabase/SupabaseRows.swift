import Foundation
import Supabase

/// Row shapes for the Supabase tables, as `SupabaseSyncService` reads and writes them.

struct CircleMembershipRow: Decodable {
    let circleId: UUID

    enum CodingKeys: String, CodingKey {
        case circleId = "circle_id"
    }
}

struct CircleIdRow: Decodable {
    let id: UUID
}

struct CircleOwnerRow: Decodable {
    let ownerUserId: UUID?

    enum CodingKeys: String, CodingKey {
        case ownerUserId = "owner_user_id"
    }
}

struct CircleMemberUserRow: Decodable {
    let userId: UUID?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
    }
}

struct SessionPayloadRow: Decodable {
    let id: UUID
    let circleId: UUID
    let title: String
    let status: String
    let buyInAmount: String
    let currencyCode: String
    let potTotal: String
    let startedAt: Date?
    let endedAt: Date?
    let summaryLine: String?
    let players: [SessionPlayerPayload]
    let payments: [SettlementPaymentPayload]

    enum CodingKeys: String, CodingKey {
        case id
        case circleId = "circle_id"
        case title
        case status
        case buyInAmount = "buy_in_amount"
        case currencyCode = "currency_code"
        case potTotal = "pot_total"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case summaryLine = "summary_line"
        case players
        case payments
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        circleId = try container.decode(UUID.self, forKey: .circleId)
        title = try container.decode(String.self, forKey: .title)
        status = try container.decode(String.self, forKey: .status)
        buyInAmount = try container.decodeIfPresent(String.self, forKey: .buyInAmount) ?? "0"
        currencyCode = try container.decodeIfPresent(String.self, forKey: .currencyCode) ?? CurrencyPreferences.defaultCurrencyCode
        potTotal = try container.decodeIfPresent(String.self, forKey: .potTotal) ?? "0"
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        summaryLine = try container.decodeIfPresent(String.self, forKey: .summaryLine)
        players = try container.decodeIfPresent([SessionPlayerPayload].self, forKey: .players) ?? []
        payments = try container.decodeIfPresent([SettlementPaymentPayload].self, forKey: .payments) ?? []
    }

    var snapshot: CloudSessionSnapshot {
        CloudSessionSnapshot(
            id: id,
            title: title,
            status: status,
            buyInAmount: Decimal(string: buyInAmount) ?? 0,
            currencyCode: currencyCode,
            potTotal: Decimal(string: potTotal) ?? 0,
            startedAt: startedAt,
            endedAt: endedAt,
            summaryLine: summaryLine,
            players: players.map(\.cloudSnapshot),
            payments: payments.map(\.cloudSnapshot)
        )
    }
}

struct CircleRow: Encodable {
    let id: UUID
    let ownerUserId: UUID?
    let name: String
    let shortCode: String
    let defaultBuyIn: String
    let currencyCode: String
    let memberCount: Int
    let gameCount: Int
    let createdAt: Date
    let lastPlayedAt: Date?
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserId = "owner_user_id"
        case name
        case shortCode = "short_code"
        case defaultBuyIn = "default_buy_in"
        case currencyCode = "currency_code"
        case memberCount = "member_count"
        case gameCount = "game_count"
        case createdAt = "created_at"
        case lastPlayedAt = "last_played_at"
        case updatedAt = "updated_at"
    }

    var details: CircleDetailsUpdate {
        CircleDetailsUpdate(
            name: name,
            shortCode: shortCode,
            defaultBuyIn: defaultBuyIn,
            currencyCode: currencyCode,
            memberCount: memberCount,
            gameCount: gameCount,
            lastPlayedAt: lastPlayedAt,
            updatedAt: updatedAt
        )
    }
}

/// A copy of a table taken when a write is queued, so a poll that lands
/// before the write goes out cannot swap in the cloud's seats.
struct OpenTableWrite {
    let id: UUID
    let inviteCode: String
    let hostDisplayName: String
    let hostPlayerKey: String
    let sessionCurrencyCode: String
    let isStarted: Bool
    let seats: [SharedTableSeat]
    let anteAmount: String
    let hand: SharedTableHand?
    let createdAt: Date
    let updatedAt: Date

    @MainActor
    init(_ table: OpenTableModel) {
        id = table.id
        inviteCode = table.inviteCode
        hostDisplayName = table.hostDisplayName
        hostPlayerKey = table.hostPlayerKey
        sessionCurrencyCode = table.sessionCurrencyCode
        isStarted = table.isStarted
        seats = table.seats
        anteAmount = table.anteAmount
        hand = table.hand
        createdAt = table.createdAt
        updatedAt = table.updatedAt
    }
}

/// Every circle column except the owner and the creation date.
struct CircleDetailsUpdate: Encodable {
    let name: String
    let shortCode: String
    let defaultBuyIn: String
    let currencyCode: String
    let memberCount: Int
    let gameCount: Int
    let lastPlayedAt: Date?
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case name
        case shortCode = "short_code"
        case defaultBuyIn = "default_buy_in"
        case currencyCode = "currency_code"
        case memberCount = "member_count"
        case gameCount = "game_count"
        case lastPlayedAt = "last_played_at"
        case updatedAt = "updated_at"
    }
}

struct CircleSummaryUpdate: Encodable {
    let memberCount: Int
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case memberCount = "member_count"
        case updatedAt = "updated_at"
    }
}

struct CircleActivityUpdate: Encodable {
    let gameCount: Int
    let lastPlayedAt: Date?
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case gameCount = "game_count"
        case lastPlayedAt = "last_played_at"
        case updatedAt = "updated_at"
    }
}

struct CircleMemberRow: Encodable {
    let id: UUID
    let circleId: UUID
    let userId: UUID?
    let displayName: String
    let initial: String
    let handle: String?
    let isCurrentUser: Bool
    let joinedAt: Date
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case circleId = "circle_id"
        case userId = "user_id"
        case displayName = "display_name"
        case initial
        case handle
        case isCurrentUser = "is_current_user"
        case joinedAt = "joined_at"
        case updatedAt = "updated_at"
    }
}

struct SessionRow: Encodable {
    let id: UUID
    let circleId: UUID
    let title: String
    let status: String
    let buyInAmount: String
    let currencyCode: String
    let potTotal: String
    let startedAt: Date?
    let endedAt: Date?
    let summaryLine: String?
    let players: [SessionPlayerPayload]
    let payments: [SettlementPaymentPayload]
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case circleId = "circle_id"
        case title
        case status
        case buyInAmount = "buy_in_amount"
        case currencyCode = "currency_code"
        case potTotal = "pot_total"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case summaryLine = "summary_line"
        case players
        case payments
        case updatedAt = "updated_at"
    }
}

struct ProfileRow: Codable {
    /// Payment columns are not readable directly, so `select *` would be refused.
    static let columns = "id, handle, handle_lower, display_name, display_name_lower, updated_at"

    let id: UUID
    let handle: String
    let handleLower: String
    let displayName: String
    let displayNameLower: String
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case handle
        case handleLower = "handle_lower"
        case displayName = "display_name"
        case displayNameLower = "display_name_lower"
        case updatedAt = "updated_at"
    }

    init(
        id: UUID,
        handle: String,
        handleLower: String,
        displayName: String,
        displayNameLower: String,
        updatedAt: Date
    ) {
        self.id = id
        self.handle = handle
        self.handleLower = handleLower
        self.displayName = displayName
        self.displayNameLower = displayNameLower
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        handle = try container.decode(String.self, forKey: .handle)
        handleLower = try container.decode(String.self, forKey: .handleLower)
        displayName = try container.decode(String.self, forKey: .displayName)
        let normalizedLower = displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        displayNameLower = try container.decodeIfPresent(String.self, forKey: .displayNameLower) ?? normalizedLower
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}

struct ProfileUpsertRow: Encodable {
    let id: UUID
    let handle: String
    let handleLower: String
    let displayName: String
    let displayNameLower: String?
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case handle
        case handleLower = "handle_lower"
        case displayName = "display_name"
        case displayNameLower = "display_name_lower"
        case updatedAt = "updated_at"
    }

    var legacyFallback: ProfileLegacyUpsertRow {
        ProfileLegacyUpsertRow(
            id: id,
            handle: handle,
            handleLower: handleLower,
            displayName: displayName,
            updatedAt: updatedAt
        )
    }
}

struct ProfileLegacyUpsertRow: Encodable {
    let id: UUID
    let handle: String
    let handleLower: String
    let displayName: String
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case handle
        case handleLower = "handle_lower"
        case displayName = "display_name"
        case updatedAt = "updated_at"
    }
}

struct ProfilePaymentRow: Decodable {
    let handleLower: String
    let paymentHandles: [String: String]?
    let preferredPayment: String?

    enum CodingKeys: String, CodingKey {
        case handleLower = "handle_lower"
        case paymentHandles = "payment_handles"
        case preferredPayment = "preferred_payment"
    }
}

struct ProfilePaymentUpdate: Encodable {
    let paymentHandles: [String: String]?
    let preferredPayment: String?
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case paymentHandles = "payment_handles"
        case preferredPayment = "preferred_payment"
        case updatedAt = "updated_at"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(paymentHandles, forKey: .paymentHandles)
        try container.encode(preferredPayment, forKey: .preferredPayment)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
}

struct FriendRequestRow: Codable {
    let id: UUID
    let fromUserId: UUID
    let fromHandle: String
    let fromDisplayName: String
    let toUserId: UUID
    let toHandle: String
    let status: String
    let createdAt: Date
    let respondedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case fromUserId = "from_user_id"
        case fromHandle = "from_handle"
        case fromDisplayName = "from_display_name"
        case toUserId = "to_user_id"
        case toHandle = "to_handle"
        case status
        case createdAt = "created_at"
        case respondedAt = "responded_at"
    }
}

struct FriendRequestResponseUpdate: Encodable {
    let status: String
    let respondedAt: Date

    enum CodingKeys: String, CodingKey {
        case status
        case respondedAt = "responded_at"
    }
}

struct CircleWithMembersRow: Decodable {
    let id: UUID
    let name: String
    let shortCode: String
    let defaultBuyIn: String
    let currencyCode: String
    let memberCount: Int
    let gameCount: Int
    let createdAt: Date
    let lastPlayedAt: Date?
    let circleMembers: [CircleMemberPayload]?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case shortCode = "short_code"
        case defaultBuyIn = "default_buy_in"
        case currencyCode = "currency_code"
        case memberCount = "member_count"
        case gameCount = "game_count"
        case createdAt = "created_at"
        case lastPlayedAt = "last_played_at"
        case circleMembers = "circle_members"
    }

    var snapshot: CloudCircleSnapshot {
        CloudCircleSnapshot(
            id: id,
            name: name,
            shortCode: shortCode,
            defaultBuyIn: Decimal(string: defaultBuyIn) ?? 20,
            currencyCode: currencyCode,
            memberCount: memberCount,
            gameCount: gameCount,
            createdAt: createdAt,
            lastPlayedAt: lastPlayedAt,
            members: (circleMembers ?? []).map { $0.snapshot(currentUserId: nil) }
        )
    }

    func pullSnapshot(currentUserId: UUID, isOwner: Bool, sessions: [SessionPayloadRow]) -> CloudCirclePullSnapshot {
        CloudCirclePullSnapshot(
            id: id,
            name: name,
            shortCode: shortCode,
            defaultBuyIn: Decimal(string: defaultBuyIn) ?? 20,
            currencyCode: currencyCode,
            memberCount: memberCount,
            gameCount: gameCount,
            createdAt: createdAt,
            lastPlayedAt: lastPlayedAt,
            isOwner: isOwner,
            members: (circleMembers ?? []).map { $0.snapshot(currentUserId: currentUserId) },
            sessions: sessions.map(\.snapshot)
        )
    }
}

struct CircleMemberPayload: Decodable {
    let id: UUID
    let userId: UUID?
    let displayName: String
    let initial: String
    let handle: String?
    let joinedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case displayName = "display_name"
        case initial
        case handle
        case joinedAt = "joined_at"
    }

    func snapshot(currentUserId: UUID?) -> CloudMemberSnapshot {
        CloudMemberSnapshot(
            id: id,
            displayName: displayName,
            initial: initial,
            handle: handle,
            userId: userId,
            isCurrentUser: userId == currentUserId,
            joinedAt: joinedAt
        )
    }
}

struct SessionPlayerPayload: Codable {
    let id: String
    let displayName: String
    let initial: String
    let buyInCount: Int
    let totalIn: String
    let finalOut: String?
    let net: String?
    let memberId: String?

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case initial
        case buyInCount = "buy_in_count"
        case totalIn = "total_in"
        case finalOut = "final_out"
        case net
        case memberId = "member_id"
    }
}

struct SettlementPaymentPayload: Codable {
    let id: String
    let fromInitial: String
    let fromName: String
    let toInitial: String
    let toName: String
    let amount: String

    enum CodingKeys: String, CodingKey {
        case id
        case fromInitial = "from_initial"
        case fromName = "from_name"
        case toInitial = "to_initial"
        case toName = "to_name"
        case amount
    }
}

extension SessionPlayerPayload {
    var cloudSnapshot: CloudSessionPlayerSnapshot {
        CloudSessionPlayerSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            displayName: displayName,
            initial: initial,
            buyInCount: buyInCount,
            totalIn: Decimal(string: totalIn) ?? 0,
            finalOut: finalOut.flatMap { Decimal(string: $0) },
            net: net.flatMap { Decimal(string: $0) },
            memberId: memberId.flatMap(UUID.init(uuidString:))
        )
    }
}

extension SettlementPaymentPayload {
    var cloudSnapshot: CloudSettlementPaymentSnapshot {
        CloudSettlementPaymentSnapshot(
            id: UUID(uuidString: id) ?? UUID(),
            fromInitial: fromInitial,
            fromName: fromName,
            toInitial: toInitial,
            toName: toName,
            amount: Decimal(string: amount) ?? 0
        )
    }
}

extension SessionPlayerModel {
    var cloudPayload: SessionPlayerPayload {
        SessionPlayerPayload(
            id: id.uuidString,
            displayName: displayName,
            initial: initial,
            buyInCount: buyInCount,
            totalIn: totalIn.cloudString,
            finalOut: finalOut?.cloudString,
            net: net?.cloudString,
            memberId: memberId?.uuidString
        )
    }
}

extension SettlementPaymentModel {
    var cloudPayload: SettlementPaymentPayload {
        SettlementPaymentPayload(
            id: id.uuidString,
            fromInitial: fromInitial,
            fromName: fromName,
            toInitial: toInitial,
            toName: toName,
            amount: amount.cloudString
        )
    }
}

extension Decimal {
    var cloudString: String {
        NSDecimalNumber(decimal: self).stringValue
    }
}

struct OpenTableRow: Codable {
    let id: UUID
    let inviteCode: String
    let hostUserId: UUID
    let hostDisplayName: String
    let hostPlayerKey: String
    let sessionCurrencyCode: String
    let isStarted: Bool
    let seats: [SharedTableSeat]
    let anteAmount: String?
    let hand: SharedTableHand?
    let createdAt: Date
    let updatedAt: Date
    var includesHandColumns = true

    enum CodingKeys: String, CodingKey {
        case id
        case inviteCode = "invite_code"
        case hostUserId = "host_user_id"
        case hostDisplayName = "host_display_name"
        case hostPlayerKey = "host_player_key"
        case sessionCurrencyCode = "session_currency_code"
        case isStarted = "is_started"
        case seats
        case anteAmount = "ante_amount"
        case hand
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(
        id: UUID,
        inviteCode: String,
        hostUserId: UUID,
        hostDisplayName: String,
        hostPlayerKey: String,
        sessionCurrencyCode: String,
        isStarted: Bool,
        seats: [SharedTableSeat],
        anteAmount: String?,
        hand: SharedTableHand?,
        createdAt: Date,
        updatedAt: Date,
        includesHandColumns: Bool = true
    ) {
        self.id = id
        self.inviteCode = inviteCode
        self.hostUserId = hostUserId
        self.hostDisplayName = hostDisplayName
        self.hostPlayerKey = hostPlayerKey
        self.sessionCurrencyCode = sessionCurrencyCode
        self.isStarted = isStarted
        self.seats = OpenTableSeatsPacking.players(in: seats)
        self.anteAmount = anteAmount
        self.hand = hand
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.includesHandColumns = includesHandColumns
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        inviteCode = try container.decode(String.self, forKey: .inviteCode)
        hostUserId = try container.decode(UUID.self, forKey: .hostUserId)
        hostDisplayName = try container.decode(String.self, forKey: .hostDisplayName)
        hostPlayerKey = try container.decode(String.self, forKey: .hostPlayerKey)
        sessionCurrencyCode = try container.decode(String.self, forKey: .sessionCurrencyCode)
        isStarted = try container.decode(Bool.self, forKey: .isStarted)
        let packed = try container.decode(OpenTablePackedSeats.self, forKey: .seats)
        seats = packed.seats
        anteAmount = try container.decodeIfPresent(String.self, forKey: .anteAmount) ?? packed.anteAmount
        hand = try container.decodeIfPresent(SharedTableHand.self, forKey: .hand) ?? packed.hand
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        includesHandColumns = true
    }

    /// Written by hand so that clearing the hand sends an explicit null instead
    /// of leaving the finished hand behind in the row. When the project has no
    /// pre-flop columns the ante and the hand ride inside `seats` instead.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(inviteCode, forKey: .inviteCode)
        try container.encode(hostUserId, forKey: .hostUserId)
        try container.encode(hostDisplayName, forKey: .hostDisplayName)
        try container.encode(hostPlayerKey, forKey: .hostPlayerKey)
        try container.encode(sessionCurrencyCode, forKey: .sessionCurrencyCode)
        try container.encode(isStarted, forKey: .isStarted)
        if includesHandColumns {
            try container.encode(seats, forKey: .seats)
            try container.encode(anteAmount, forKey: .anteAmount)
            try container.encode(hand, forKey: .hand)
        } else {
            try container.encode(
                OpenTablePackedSeats(seats: seats, anteAmount: anteAmount ?? "0", hand: hand),
                forKey: .seats
            )
        }
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    var withoutHandColumns: OpenTableRow {
        var row = self
        row.includesHandColumns = false
        return row
    }

    var snapshot: CloudOpenTableSnapshot {
        CloudOpenTableSnapshot(
            id: id,
            inviteCode: inviteCode,
            hostDisplayName: hostDisplayName,
            hostPlayerKey: hostPlayerKey,
            sessionCurrencyCode: sessionCurrencyCode,
            isStarted: isStarted,
            seats: seats,
            anteAmount: anteAmount ?? "0",
            hand: hand,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

struct OpenTablePlayUpdate: Encodable {
    let isStarted: Bool
    let seats: [SharedTableSeat]
    let anteAmount: String
    let hand: SharedTableHand?
    let updatedAt: Date
    var includesHandColumns = true

    enum CodingKeys: String, CodingKey {
        case isStarted = "is_started"
        case seats
        case anteAmount = "ante_amount"
        case hand
        case updatedAt = "updated_at"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(isStarted, forKey: .isStarted)
        if includesHandColumns {
            try container.encode(seats, forKey: .seats)
            try container.encode(anteAmount, forKey: .anteAmount)
            try container.encode(hand, forKey: .hand)
        } else {
            try container.encode(
                OpenTablePackedSeats(seats: seats, anteAmount: anteAmount, hand: hand),
                forKey: .seats
            )
        }
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    var withoutHandColumns: OpenTablePlayUpdate {
        var update = self
        update.includesHandColumns = false
        return update
    }
}

struct OpenTableStartedUpdate: Encodable {
    let isStarted: Bool
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case isStarted = "is_started"
        case updatedAt = "updated_at"
    }
}

struct MergeOpenTableSeatParams: Encodable {
    let inviteCode: String
    let seat: SharedTableSeat

    enum CodingKeys: String, CodingKey {
        case inviteCode = "p_invite_code"
        case seat = "p_seat"
    }
}
