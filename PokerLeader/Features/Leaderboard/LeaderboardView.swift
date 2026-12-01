import SwiftUI

struct LeaderboardView: View {
    var body: some View {
        CirclePickerScreen(
            eyebrow: "Leaderboards",
            title: "Board",
            subtitle: "Choose a circle to view its all-time standings.",
            emptyTitle: "No circles yet",
            emptySystemImage: "trophy"
        ) { circle in
            CircleLeaderboardSheet(circle: circle)
        }
    }
}
