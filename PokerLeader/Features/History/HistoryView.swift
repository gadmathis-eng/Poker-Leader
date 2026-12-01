import SwiftUI

struct HistoryView: View {
    var body: some View {
        CirclePickerScreen(
            eyebrow: "Past games",
            title: "History",
            subtitle: "Choose a circle to view its settled games.",
            emptyTitle: "No circles yet",
            emptySystemImage: "person.3"
        ) { circle in
            CircleHistorySheet(circle: circle)
        }
    }
}
