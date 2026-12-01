import SwiftUI

struct CreateTableButton: View {
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(isBusy ? "Creating..." : "Create new table", systemImage: "plus.circle.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(AppTheme.positive)
                .foregroundStyle(AppTheme.contrastText)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(isBusy)
        .accessibilityLabel("Create new table")
        .accessibilityHint("Starts a new hosted poker table")
    }
}
