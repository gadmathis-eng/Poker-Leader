import Foundation
import OSLog
import SwiftData

enum ModelContainerSetup {
    private static let logger = Logger(subsystem: "com.potmaster.app", category: "Persistence")

    static let schema = Schema([
        CircleModel.self,
        MemberModel.self,
        SessionModel.self,
        SessionPlayerModel.self,
        SettlementPaymentModel.self,
        FriendRequestModel.self,
        AppNotificationModel.self,
        OpenTableModel.self
    ])

    /// Never crashes on launch. A store that will not open (for example after a
    /// model change SwiftData cannot migrate) is moved aside and a fresh one is
    /// created; signed-in players get their circles back from the cloud.
    static func makeContainer() -> ModelContainer {
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            logger.error("Could not open the local store: \(error.localizedDescription, privacy: .public)")
        }

        moveStoreAside(at: config.url)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            logger.error("Could not recreate the local store: \(error.localizedDescription, privacy: .public)")
        }

        do {
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        } catch {
            fatalError("Failed to create even an in-memory ModelContainer: \(error)")
        }
    }

    private static func moveStoreAside(at url: URL) {
        let fileManager = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        for suffix in ["", "-shm", "-wal"] {
            let file = URL(fileURLWithPath: url.path + suffix)
            guard fileManager.fileExists(atPath: file.path) else { continue }
            let backup = URL(fileURLWithPath: url.path + ".broken-\(stamp)" + suffix)
            try? fileManager.moveItem(at: file, to: backup)
        }
    }
}
