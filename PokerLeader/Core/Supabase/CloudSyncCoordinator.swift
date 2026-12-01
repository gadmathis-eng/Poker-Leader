import Foundation
import SwiftData

@MainActor
enum CloudSyncCoordinator {
    static func restoreAccountAndSync(context: ModelContext) async {
        guard await isSignedIn() else { return }

        await AccountSessionCoordinator.restoreProfileFromCloudIfAvailable()

        let displayName = UserDefaults.standard.string(forKey: SettingsKey.displayName) ?? MemberModel.placeholderName
        let playerHandle = UserDefaults.standard.string(forKey: SettingsKey.playerHandle) ?? MemberModel.placeholderHandle
        await pull(context: context, displayName: displayName, playerHandle: playerHandle)
    }

    static func syncAll(
        context: ModelContext,
        displayName: String,
        playerHandle: String
    ) async {
        guard await isSignedIn() else { return }
        await pull(context: context, displayName: displayName, playerHandle: playerHandle)
    }

    private static func isSignedIn() async -> Bool {
        guard SupabaseBootstrap.isConfigured else { return false }
        await SupabaseAuthManager.shared.refreshSession()
        return SupabaseAuthManager.shared.isSignedIn
    }

    private static func pull(
        context: ModelContext,
        displayName: String,
        playerHandle: String
    ) async {
        let circleRepository = CircleRepository(context: context)
        let notificationRepository = NotificationRepository(context: context)

        do {
            try await circleRepository.syncFromCloud(
                displayName: displayName,
                playerHandle: playerHandle
            )
        } catch {
            return
        }

        let circles = (try? circleRepository.fetchAll()) ?? []
        notificationRepository.syncGamePlayedNotifications(in: circles)
        await notificationRepository.syncIncomingFriendRequests()
        await notificationRepository.syncOutgoingFriendRequests()
    }
}
