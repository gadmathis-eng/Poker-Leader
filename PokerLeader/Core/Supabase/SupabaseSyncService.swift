import Foundation
import Supabase

@MainActor
final class SupabaseSyncService {
    static let shared = SupabaseSyncService()

    private init() {}

    /// Cleared for the rest of the session the first time the cloud rejects the
    /// pre-flop columns. After that the ante and the hand ride inside `seats`.
    private(set) var openTablesHasHandColumns = true

    /// Cleared once the cloud says the atomic seat-merge function is not there,
    /// so seating falls back to writing the whole seat list instead of asking
    /// for a function that this project has not been given yet.
    private(set) var openTablesHasSeatMerge = true

    @discardableResult
    func ensureReady() async throws -> String {
        let client = try SupabaseBootstrap.requireClient()

        if let session = try? await client.auth.session {
            return session.user.id.uuidString
        }

        throw SupabaseSyncError.notSignedIn
    }

    func fetchCirclesForCurrentUser() async throws -> [CloudCirclePullSnapshot] {
        let userId = try await ensureReady()
        guard let currentUserUUID = UUID(uuidString: userId) else {
            throw SupabaseSyncError.notSignedIn
        }

        let client = try SupabaseBootstrap.requireClient()

        let ownedRows: [CircleWithMembersRow] = try await client
            .from("circles")
            .select("*, circle_members(*)")
            .eq("owner_user_id", value: userId)
            .execute()
            .value

        let memberships: [CircleMembershipRow] = try await client
            .from("circle_members")
            .select("circle_id")
            .eq("user_id", value: userId)
            .execute()
            .value

        let ownedIds = Set(ownedRows.map(\.id))
        let memberOnlyIds = Set(memberships.map(\.circleId)).subtracting(ownedIds)

        var memberRows: [CircleWithMembersRow] = []
        if !memberOnlyIds.isEmpty {
            memberRows = try await client
                .from("circles")
                .select("*, circle_members(*)")
                .in("id", values: memberOnlyIds.map(\.uuidString))
                .execute()
                .value
        }

        let circleIds = (ownedRows + memberRows).map(\.id.uuidString)
        var sessionsByCircle: [UUID: [SessionPayloadRow]] = [:]
        if !circleIds.isEmpty {
            let sessionRows: [SessionPayloadRow] = try await client
                .from("sessions")
                .select()
                .in("circle_id", values: circleIds)
                .execute()
                .value
            sessionsByCircle = Dictionary(grouping: sessionRows, by: \.circleId)
        }

        return ownedRows.map {
            $0.pullSnapshot(currentUserId: currentUserUUID, isOwner: true, sessions: sessionsByCircle[$0.id] ?? [])
        } + memberRows.map {
            $0.pullSnapshot(currentUserId: currentUserUUID, isOwner: false, sessions: sessionsByCircle[$0.id] ?? [])
        }
    }

    func upsertCircle(_ circle: CircleModel) async throws {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let row = CircleRow(
            id: circle.id,
            ownerUserId: UUID(uuidString: userId),
            name: circle.name,
            shortCode: circle.shortCode.uppercased(),
            defaultBuyIn: circle.defaultBuyIn.cloudString,
            currencyCode: circle.currencyCode,
            memberCount: circle.members.count,
            gameCount: circle.gameCount,
            createdAt: circle.createdAt,
            lastPlayedAt: circle.lastPlayedAt,
            updatedAt: .now
        )

        // The owner is only written when the circle is first created. Members
        // edit the rest of the row, and must never take the circle over.
        try await client
            .from("circles")
            .upsert(row, returning: .minimal, ignoreDuplicates: true)
            .execute()
        try await client
            .from("circles")
            .update(row.details)
            .eq("id", value: circle.id.uuidString)
            .execute()

        for member in circle.members {
            try await upsertMember(member, in: circle)
        }

        for session in circle.sessions {
            try await upsertSession(session)
        }
    }

    func upsertMember(_ member: MemberModel, in circle: CircleModel) async throws {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let row = CircleMemberRow(
            id: member.id,
            circleId: circle.id,
            userId: member.isCurrentUser ? UUID(uuidString: userId) : nil,
            displayName: member.displayName,
            initial: member.initial.uppercased(),
            handle: member.handle,
            isCurrentUser: member.isCurrentUser,
            joinedAt: member.joinedAt,
            updatedAt: .now
        )

        try await client.from("circle_members").upsert(row).execute()
        try await client
            .from("circles")
            .update(CircleSummaryUpdate(memberCount: circle.members.count, updatedAt: .now))
            .eq("id", value: circle.id.uuidString)
            .execute()
    }

    func upsertSession(_ session: SessionModel) async throws {
        guard let circle = session.circle else {
            throw SupabaseSyncError.missingCircle
        }

        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let row = SessionRow(
            id: session.id,
            circleId: circle.id,
            title: session.title,
            status: session.status.rawValue,
            buyInAmount: session.buyInAmount.cloudString,
            currencyCode: session.currencyCode,
            potTotal: session.potTotal.cloudString,
            startedAt: session.startedAt,
            endedAt: session.endedAt,
            summaryLine: session.summaryLine,
            players: session.players.map(\.cloudPayload),
            payments: session.payments.map(\.cloudPayload),
            updatedAt: .now
        )

        try await client.from("sessions").upsert(row).execute()
        try await client
            .from("circles")
            .update(
                CircleActivityUpdate(
                    gameCount: circle.gameCount,
                    lastPlayedAt: circle.lastPlayedAt,
                    updatedAt: .now
                )
            )
            .eq("id", value: circle.id.uuidString)
            .execute()
    }

    func deleteCircle(id: UUID) async throws {
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        try await client.from("circles").delete().eq("id", value: id.uuidString).execute()
    }

    func leaveCircle(circleId: UUID) async throws {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        try await client
            .from("circle_members")
            .delete()
            .eq("circle_id", value: circleId.uuidString)
            .eq("user_id", value: userId)
            .execute()
    }

    func deleteMembers(ids: [UUID], circleId: UUID, memberCount: Int) async throws {
        guard !ids.isEmpty else { return }
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        for id in ids {
            try await client
                .from("circle_members")
                .delete()
                .eq("id", value: id.uuidString)
                .execute()
        }
        try await client
            .from("circles")
            .update(CircleSummaryUpdate(memberCount: memberCount, updatedAt: .now))
            .eq("id", value: circleId.uuidString)
            .execute()
    }

    func deleteCurrentUserAccount() async throws {
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        try await client.rpc("delete_own_account").execute()
    }

    func upsertUserProfile(handle: String, displayName: String) async throws {
        let userId = try await ensureReady()
        guard let normalizedHandle = MemberModel.normalizedHandle(handle) else { return }
        let cleanedDisplayName = DisplayNameService.normalized(displayName)

        if try await isNicknameTaken(normalizedHandle, excludingCurrentUser: true) {
            throw SupabaseSyncError.nicknameTaken(normalizedHandle)
        }

        if try await isDisplayNameTaken(cleanedDisplayName, excludingCurrentUser: true) {
            throw SupabaseSyncError.displayNameTaken(cleanedDisplayName)
        }

        let client = try SupabaseBootstrap.requireClient()
        let row = ProfileUpsertRow(
            id: UUID(uuidString: userId)!,
            handle: normalizedHandle,
            handleLower: normalizedHandle.lowercased(),
            displayName: cleanedDisplayName,
            displayNameLower: cleanedDisplayName.lowercased(),
            updatedAt: .now
        )

        do {
            try await client.from("profiles").upsert(row, returning: .minimal).execute()
        } catch {
            try await client.from("profiles").upsert(row.legacyFallback, returning: .minimal).execute()
        }
    }

    func updatePaymentProfile(_ profile: PaymentProfile) async throws {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        try await client
            .from("profiles")
            .update(
                ProfilePaymentUpdate(
                    paymentHandles: profile.isEmpty ? nil : profile.rawHandles,
                    preferredPayment: profile.preferred?.rawValue,
                    updatedAt: .now
                ),
                returning: .minimal
            )
            .eq("id", value: userId)
            .execute()
    }

    /// Payment usernames for the given app handles, keyed by
    /// `PaymentLinkBuilder.profileKey(for:)`. Players without any are left out.
    func fetchPaymentProfiles(handles: [String]) async throws -> [String: PaymentProfile] {
        _ = try await ensureReady()
        let keys = Array(Set(handles.compactMap(PaymentLinkBuilder.profileKey(for:))))
        guard !keys.isEmpty else { return [:] }

        let client = try SupabaseBootstrap.requireClient()
        let rows: [ProfilePaymentRow]
        do {
            // Only returns people who share a circle with the signed-in user.
            rows = try await client
                .rpc("payment_profiles_for_handles", params: ["p_handles": keys])
                .execute()
                .value
        } catch {
            // Projects that have not run 20261201120000_harden_rls.sql yet.
            rows = try await client
                .from("profiles")
                .select("handle_lower, payment_handles, preferred_payment")
                .in("handle_lower", values: keys)
                .execute()
                .value
        }

        var profiles: [String: PaymentProfile] = [:]
        for row in rows {
            let profile = PaymentProfile(rawHandles: row.paymentHandles, preferred: row.preferredPayment)
            if !profile.isEmpty {
                profiles[row.handleLower] = profile
            }
        }
        return profiles
    }

    func isDisplayNameTaken(_ displayName: String, excludingCurrentUser: Bool = true) async throws -> Bool {
        _ = try await ensureReady()
        let cleanedDisplayName = DisplayNameService.normalized(displayName)
        guard !cleanedDisplayName.isEmpty, !MemberModel.isPlaceholderName(cleanedDisplayName) else { return false }

        let client = try SupabaseBootstrap.requireClient()
        let lower = cleanedDisplayName.lowercased()
        let rows = try await matchingProfiles(forDisplayNameLower: lower, client: client)

        guard let row = rows.first else { return false }

        if excludingCurrentUser,
           let userId = SupabaseAuthManager.shared.userId,
           row.id.uuidString == userId {
            return false
        }

        return true
    }

    private func matchingProfiles(forDisplayNameLower lower: String, client: SupabaseClient) async throws -> [ProfileRow] {
        if let rows: [ProfileRow] = try? await client
            .from("profiles")
            .select(ProfileRow.columns)
            .eq("display_name_lower", value: lower)
            .limit(1)
            .execute()
            .value,
           !rows.isEmpty {
            return rows
        }

        return []
    }

    func isNicknameTaken(_ handle: String, excludingCurrentUser: Bool = true) async throws -> Bool {
        guard let normalizedHandle = MemberModel.normalizedHandle(handle) else { return false }
        guard let profile = try await findUserProfile(handle: normalizedHandle) else { return false }

        if excludingCurrentUser,
           let userId = SupabaseAuthManager.shared.userId,
           profile.userId == userId {
            return false
        }

        return true
    }

    func fetchCurrentUserProfile() async throws -> CloudUserProfile? {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let rows: [ProfileRow] = try await client
            .from("profiles")
            .select(ProfileRow.columns)
            .eq("id", value: userId)
            .limit(1)
            .execute()
            .value

        guard let row = rows.first else { return nil }
        return CloudUserProfile(
            userId: row.id.uuidString,
            handle: row.handle,
            displayName: row.displayName
        )
    }

    func findUserProfile(handle: String) async throws -> CloudUserProfile? {
        _ = try await ensureReady()
        guard let normalizedHandle = MemberModel.normalizedHandle(handle) else { return nil }

        let client = try SupabaseBootstrap.requireClient()
        let rows: [ProfileRow] = try await client
            .from("profiles")
            .select(ProfileRow.columns)
            .eq("handle_lower", value: normalizedHandle.lowercased())
            .limit(1)
            .execute()
            .value

        guard let row = rows.first else { return nil }
        return CloudUserProfile(
            userId: row.id.uuidString,
            handle: row.handle,
            displayName: row.displayName
        )
    }

    func sendFriendRequest(
        to target: CloudUserProfile,
        fromUserId: String,
        fromHandle: String,
        fromDisplayName: String
    ) async throws -> String {
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        let requestId = UUID()

        let row = FriendRequestRow(
            id: requestId,
            fromUserId: UUID(uuidString: fromUserId)!,
            fromHandle: fromHandle,
            fromDisplayName: fromDisplayName,
            toUserId: UUID(uuidString: target.userId)!,
            toHandle: target.handle,
            status: "pending",
            createdAt: .now,
            respondedAt: nil
        )

        try await client.from("friend_requests").insert(row).execute()
        return requestId.uuidString
    }

    func fetchIncomingFriendRequests() async throws -> [CloudIncomingFriendRequest] {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let rows: [FriendRequestRow] = try await client
            .from("friend_requests")
            .select()
            .eq("to_user_id", value: userId)
            .eq("status", value: "pending")
            .execute()
            .value

        return rows.map {
            CloudIncomingFriendRequest(
                id: $0.id.uuidString,
                fromUserId: $0.fromUserId.uuidString,
                fromHandle: $0.fromHandle,
                fromDisplayName: $0.fromDisplayName,
                createdAt: $0.createdAt,
                status: $0.status
            )
        }
    }

    func respondToFriendRequest(requestId: String, accept: Bool) async throws {
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        let status = accept ? "accepted" : "declined"

        try await client
            .from("friend_requests")
            .update(FriendRequestResponseUpdate(status: status, respondedAt: .now))
            .eq("id", value: requestId)
            .execute()
    }

    func fetchOutgoingFriendRequests() async throws -> [CloudOutgoingFriendRequest] {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let rows: [FriendRequestRow] = try await client
            .from("friend_requests")
            .select()
            .eq("from_user_id", value: userId)
            .execute()
            .value

        return rows.map {
            CloudOutgoingFriendRequest(
                id: $0.id.uuidString,
                toHandle: $0.toHandle,
                toDisplayName: $0.toHandle,
                status: $0.status,
                createdAt: $0.createdAt
            )
        }
    }

    func fetchCircle(inviteCode: String) async throws -> CloudCircleSnapshot? {
        _ = try await ensureReady()
        let normalized = inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let client = try SupabaseBootstrap.requireClient()

        let rows: [CircleWithMembersRow] = try await client
            .from("circles")
            .select("*, circle_members(*)")
            .eq("short_code", value: normalized)
            .limit(1)
            .execute()
            .value

        guard let row = rows.first else { return nil }
        return row.snapshot
    }

    func fetchOpenTable(inviteCode: String) async throws -> CloudOpenTableSnapshot? {
        _ = try await ensureReady()
        let normalized = TableInviteDeepLink.normalizedCode(inviteCode)
        let client = try SupabaseBootstrap.requireClient()

        let rows: [OpenTableRow] = try await client
            .from("open_tables")
            .select()
            .eq("invite_code", value: normalized)
            .limit(1)
            .execute()
            .value

        return rows.first?.snapshot
    }

    /// Every open table hosted by someone who shares a circle with the signed-in
    /// user, newest first. The user's own tables are left out.
    func fetchCircleLiveTables() async throws -> [CloudOpenTableSnapshot] {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let owned: [CircleIdRow] = try await client
            .from("circles")
            .select("id")
            .eq("owner_user_id", value: userId)
            .execute()
            .value

        let memberships: [CircleMembershipRow] = try await client
            .from("circle_members")
            .select("circle_id")
            .eq("user_id", value: userId)
            .execute()
            .value

        let circleIds = Set(owned.map(\.id)).union(memberships.map(\.circleId)).map(\.uuidString)
        guard !circleIds.isEmpty else { return [] }

        let members: [CircleMemberUserRow] = try await client
            .from("circle_members")
            .select("user_id")
            .in("circle_id", values: circleIds)
            .execute()
            .value

        let owners: [CircleOwnerRow] = try await client
            .from("circles")
            .select("owner_user_id")
            .in("id", values: circleIds)
            .execute()
            .value

        let hostIds = Set(members.compactMap(\.userId) + owners.compactMap(\.ownerUserId))
            .map(\.uuidString)
            .filter { $0.caseInsensitiveCompare(userId) != .orderedSame }
        guard !hostIds.isEmpty else { return [] }

        // A table nobody has touched for a day was abandoned, not left live.
        let staleCutoff = ISO8601DateFormatter().string(from: Date.now.addingTimeInterval(-24 * 60 * 60))
        let rows: [OpenTableRow] = try await client
            .from("open_tables")
            .select()
            .in("host_user_id", values: hostIds)
            .gte("updated_at", value: staleCutoff)
            .order("updated_at", ascending: false)
            .execute()
            .value

        return rows.map(\.snapshot)
    }

    func upsertOpenTable(_ table: OpenTableModel) async throws {
        try await upsertOpenTable(OpenTableWrite(table))
    }

    func upsertOpenTable(_ table: OpenTableWrite) async throws {
        let userId = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        guard let hostUserId = UUID(uuidString: userId) else {
            throw SupabaseSyncError.notSignedIn
        }

        let row = OpenTableRow(
            id: table.id,
            inviteCode: table.inviteCode,
            hostUserId: hostUserId,
            hostDisplayName: table.hostDisplayName,
            hostPlayerKey: table.hostPlayerKey,
            sessionCurrencyCode: table.sessionCurrencyCode,
            isStarted: table.isStarted,
            seats: table.seats,
            anteAmount: table.anteAmount,
            hand: table.hand,
            createdAt: table.createdAt,
            updatedAt: table.updatedAt,
            includesHandColumns: openTablesHasHandColumns
        )

        do {
            try await client.from("open_tables").upsert(row).execute()
        } catch {
            guard shouldRetryWithoutHandColumns(after: error) else { throw error }
            try await client.from("open_tables").upsert(row.withoutHandColumns).execute()
        }
    }

    func updateOpenTableSeats(_ table: OpenTableModel) async throws {
        try await updateOpenTableSeats(OpenTableWrite(table))
    }

    func updateOpenTableSeats(_ table: OpenTableWrite) async throws {
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        let update = OpenTablePlayUpdate(
            isStarted: table.isStarted,
            seats: table.seats,
            anteAmount: table.anteAmount,
            hand: table.hand,
            updatedAt: table.updatedAt,
            includesHandColumns: openTablesHasHandColumns
        )

        do {
            try await client
                .from("open_tables")
                .update(update)
                .eq("invite_code", value: table.inviteCode)
                .execute()
        } catch {
            guard shouldRetryWithoutHandColumns(after: error) else { throw error }
            try await client
                .from("open_tables")
                .update(update.withoutHandColumns)
                .eq("invite_code", value: table.inviteCode)
                .execute()
        }
    }

    /// Dedicated hand columns are preferred. When they are missing the same
    /// write is sent again with the ante and the hand packed into `seats`, so
    /// friends still see the pot without a new migration.
    private func shouldRetryWithoutHandColumns(after error: Error) -> Bool {
        guard openTablesHasHandColumns, OpenTableSchema.isMissingHandColumn(error) else { return false }
        openTablesHasHandColumns = false
        return true
    }

    func deleteOpenTable(inviteCode: String) async throws {
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        try await client
            .from("open_tables")
            .delete()
            .eq("invite_code", value: TableInviteDeepLink.normalizedCode(inviteCode))
            .execute()
    }

    /// Seats one player under a row lock in the cloud, so two phones sitting down
    /// at the same moment cannot overwrite each other's seat. Returns nil when the
    /// project has not been given the seat-merge function yet.
    func mergeOpenTableSeat(_ seat: SharedTableSeat, inviteCode: String) async throws -> [SharedTableSeat]? {
        guard openTablesHasSeatMerge else { return nil }
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()
        let params = MergeOpenTableSeatParams(
            inviteCode: TableInviteDeepLink.normalizedCode(inviteCode),
            seat: seat
        )

        do {
            let seats: [SharedTableSeat] = try await client
                .rpc("merge_open_table_seat", params: params)
                .execute()
                .value
            return OpenTableSeatsPacking.players(in: seats)
        } catch {
            guard OpenTableSchema.isMissingSeatMerge(error) else { throw error }
            openTablesHasSeatMerge = false
            return nil
        }
    }

    func markOpenTableStarted(inviteCode: String) async throws {
        _ = try await ensureReady()
        let client = try SupabaseBootstrap.requireClient()

        try await client
            .from("open_tables")
            .update(OpenTableStartedUpdate(isStarted: true, updatedAt: .now))
            .eq("invite_code", value: TableInviteDeepLink.normalizedCode(inviteCode))
            .execute()
    }
}
