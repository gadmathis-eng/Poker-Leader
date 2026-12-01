import Foundation

struct SettlementPayment: Identifiable, Equatable {
    let fromName: String
    let fromInitial: String
    let toName: String
    let toInitial: String
    let amount: Decimal
    var fromHandle: String? = nil
    var toHandle: String? = nil

    var id: String { "\(fromName)|\(toName)|\(amount)" }
}

struct PlayerNet: Identifiable {
    let id: UUID
    let name: String
    let initial: String
    let net: Decimal
    var handle: String? = nil
}

enum SettlementService {
    /// `handles` maps a session player's member id to their app handle.
    static func computeNets(players: [SessionPlayerModel], handles: [UUID: String] = [:]) -> [PlayerNet] {
        players.map { player in
            let out = player.finalOut ?? 0
            let net = out - player.totalIn
            return PlayerNet(
                id: player.id,
                name: player.displayName,
                initial: player.initial,
                net: net,
                handle: player.memberId.flatMap { handles[$0] }
            )
        }
        .sorted { $0.net > $1.net }
    }

    /// App handles for everyone in the session's circle, keyed by member id.
    /// The current user falls back to their own profile handle.
    static func memberHandles(for session: SessionModel, preferredHandle: String?) -> [UUID: String] {
        var handles: [UUID: String] = [:]
        for member in session.circle?.members ?? [] {
            let handle = MemberModel.normalizedHandle(member.handle)
                ?? (member.isCurrentUser ? MemberModel.normalizedHandle(preferredHandle) : nil)
            if let handle, !MemberModel.isPlaceholderHandle(handle) {
                handles[member.id] = handle
            }
        }
        return handles
    }

    /// Fills in handles on saved session payments by matching player names.
    static func payments(for session: SessionModel, nets: [PlayerNet]) -> [SettlementPayment] {
        let handleByName = Dictionary(
            nets.compactMap { net in net.handle.map { (net.name, $0) } },
            uniquingKeysWith: { first, _ in first }
        )
        return session.payments.map {
            SettlementPayment(
                fromName: $0.fromName,
                fromInitial: $0.fromInitial,
                toName: $0.toName,
                toInitial: $0.toInitial,
                amount: $0.amount,
                fromHandle: handleByName[$0.fromName],
                toHandle: handleByName[$0.toName]
            )
        }
    }

    static func potIsBalanced(players: [SessionPlayerModel]) -> (balanced: Bool, totalIn: Decimal, totalOut: Decimal) {
        let totalIn = players.reduce(0) { $0 + $1.totalIn }
        let totalOut = players.reduce(0) { $0 + ($1.finalOut ?? 0) }
        return (totalIn == totalOut, totalIn, totalOut)
    }

    static func missingAmount(players: [SessionPlayerModel]) -> Decimal {
        let check = potIsBalanced(players: players)
        return abs(check.totalIn - check.totalOut)
    }

    /// What this player walks away with. A hand still being played is treated as
    /// cancelled, so bets go back to the people who put them in.
    static func cashOut(for seat: SharedTableSeat, hand: SharedTableHand?) -> Decimal {
        guard let hand, let handSeat = hand.seat(forPlayerKey: seat.playerKey) else {
            return seat.amountDecimal
        }
        if hand.isComplete {
            return (handSeat.remaining + handSeat.awardedDecimal + handSeat.toppedUpDecimal)
                .roundedToHundredths
        }
        return (handSeat.stackDecimal + handSeat.toppedUpDecimal).roundedToHundredths
    }

    static func computeNets(seats: [SharedTableSeat], hand: SharedTableHand? = nil) -> [PlayerNet] {
        seats.map { seat in
            PlayerNet(
                id: seat.id,
                name: seat.playerName,
                initial: initial(for: seat.playerName),
                net: cashOut(for: seat, hand: hand) - seat.boughtInDecimal,
                handle: seat.handle
            )
        }
        .sorted { $0.net > $1.net }
    }

    static func minimumPayments(seats: [SharedTableSeat], hand: SharedTableHand? = nil) -> [SettlementPayment] {
        minimumPayments(nets: computeNets(seats: seats, hand: hand))
    }

    static func initial(for name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() } ?? "?"
    }

    static func minimumPayments(nets: [PlayerNet]) -> [SettlementPayment] {
        var creditors: [(String, String, Decimal, String?)] = []
        var debtors: [(String, String, Decimal, String?)] = []

        for net in nets {
            if net.net > 0 {
                creditors.append((net.name, net.initial, net.net, net.handle))
            } else if net.net < 0 {
                debtors.append((net.name, net.initial, abs(net.net), net.handle))
            }
        }

        creditors.sort { $0.2 > $1.2 }
        debtors.sort { $0.2 > $1.2 }

        var payments: [SettlementPayment] = []
        var ci = 0
        var di = 0

        while ci < creditors.count && di < debtors.count {
            let pay = min(creditors[ci].2, debtors[di].2)
            if pay > 0 {
                payments.append(SettlementPayment(
                    fromName: debtors[di].0,
                    fromInitial: debtors[di].1,
                    toName: creditors[ci].0,
                    toInitial: creditors[ci].1,
                    amount: pay,
                    fromHandle: debtors[di].3,
                    toHandle: creditors[ci].3
                ))
            }
            var creditor = creditors[ci]
            creditor.2 -= pay
            creditors[ci] = creditor
            var debtor = debtors[di]
            debtor.2 -= pay
            debtors[di] = debtor
            if creditors[ci].2 == 0 { ci += 1 }
            if debtors[di].2 == 0 { di += 1 }
        }

        return payments
    }
}
