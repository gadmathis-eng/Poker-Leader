import Foundation
import SwiftData

/// Gives every member a handle and brings session player names in line with
/// their member, for data saved before handles existed.
enum PlayerNicknameMigration {
    static func run(context: ModelContext) {
        let defaults = UserDefaults.standard

        let descriptor = FetchDescriptor<CircleModel>()
        guard let circles = try? context.fetch(descriptor) else { return }

        let currentUserIds = Set(circles.flatMap(\.members).filter(\.isCurrentUser).map(\.id))
        let existingNonCurrentHandles = Set(
            circles
                .flatMap(\.members)
                .filter { !currentUserIds.contains($0.id) }
                .compactMap { MemberModel.normalizedHandle($0.handle) }
        )

        let storedDisplayName = defaults.string(forKey: SettingsKey.displayName) ?? MemberModel.placeholderName
        let preferredHandle = MemberModel.isPlaceholderName(storedDisplayName)
            ? MemberModel.placeholderHandle
            : MemberModel.generatedUniqueHandle(for: storedDisplayName, existingHandles: existingNonCurrentHandles)

        if MemberModel.isPlaceholderHandle(defaults.string(forKey: SettingsKey.playerHandle)) && !MemberModel.isPlaceholderName(storedDisplayName) {
            defaults.set(preferredHandle, forKey: SettingsKey.playerHandle)
        }

        for circle in circles {
            let currentUserIds = Set(circle.members.filter(\.isCurrentUser).map(\.id))
            let memberById = Dictionary(uniqueKeysWithValues: circle.members.map { ($0.id, $0) })

            for member in circle.members where member.isCurrentUser {
                if MemberModel.isPlaceholderHandle(member.handle), !MemberModel.isPlaceholderName(member.displayName) {
                    let existingHandles = Set(
                        circle.members
                            .filter { $0.id != member.id }
                            .compactMap { MemberModel.normalizedHandle($0.handle) }
                    )
                    member.handle = MemberModel.generatedUniqueHandle(for: member.displayName, existingHandles: existingHandles)
                }
            }

            for member in circle.members where member.handle?.isEmpty ?? true {
                if let demoHandle = demoHandle(for: member.displayName) {
                    member.handle = demoHandle
                }
            }

            for session in circle.sessions {
                for player in session.players {
                    if let memberId = player.memberId, let member = memberById[memberId] {
                        let displayName = member.displayName(preferredHandle: currentUserIds.contains(memberId) ? preferredHandle : nil)
                        if player.displayName != displayName {
                            player.displayName = displayName
                        }
                    } else if MemberModel.isPlaceholderName(player.displayName) {
                        player.displayName = preferredHandle
                    }
                }
            }
        }

        try? context.save()
    }

    /// Handles for the members `SampleDataSeeder` created before it set them.
    private static func demoHandle(for displayName: String) -> String? {
        switch displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "player a": "@ace"
        case "player l": "@lucky"
        case "player s": "@stacks"
        case "player k": "@king"
        case "alex": "@alexplaysaces"
        case "ben": "@bigblindben"
        case "josh": "@joshjams"
        case "max": "@maxvalue"
        case "dan": "@danger_dan"
        default: nil
        }
    }
}
