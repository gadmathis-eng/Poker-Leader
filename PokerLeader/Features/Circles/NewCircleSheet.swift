import SwiftUI
import SwiftData

struct NewCircleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.displayName) private var displayName = MemberModel.placeholderName
    @AppStorage(SettingsKey.playerHandle) private var playerHandle = MemberModel.placeholderHandle
    @State private var name = ""
    @State private var currencyCode: String
    @State private var showingCurrencyPicker = false
    @State private var isCreating = false
    @State private var errorMessage: String?
    @State private var showSignIn = false
    @State private var authManager = SupabaseAuthManager.shared

    init() {
        _currencyCode = State(initialValue: UserDefaults.standard.string(forKey: SettingsKey.preferredCurrencyCode) ?? CurrencyPreferences.defaultCurrencyCode)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 0) {
                    TextField("Circle nickname", text: $name)
                        .textInputAutocapitalization(.words)
                        .padding()
                        .foregroundStyle(AppTheme.text)

                    Divider().overlay(AppTheme.cardBorder)

                    HStack {
                        Text("Currency")
                            .foregroundStyle(AppTheme.text)
                        Spacer()
                        CurrencyChipButton(currencyCode: currencyCode) {
                            showingCurrencyPicker = true
                        }
                    }
                    .padding()
                }
                .background(AppTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))

                Text("A unique invite code is created automatically, so circles with similar nicknames never overlap.")
                    .font(.caption)
                    .foregroundStyle(AppTheme.muted)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AppTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius))

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(AppTheme.negative)
                }

                Spacer()
            }
            .padding()
            .background(AppTheme.background)
            .navigationTitle("New circle")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isCreating)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isCreating ? "Creating..." : "Create") { createCircle() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !CurrencyPreferences.isValidCurrencyCode(currencyCode) || isCreating)
                }
            }
            .sheet(isPresented: $showingCurrencyPicker) {
                CurrencyPickerSheet(selectedCurrencyCode: currencyCode) { code in
                    currencyCode = CurrencyPreferences.normalizedCurrencyCode(code)
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showSignIn) {
                SignInSheet()
                    .modelContext(context)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .onChange(of: authManager.isSignedIn) { _, signedIn in
                if signedIn {
                    showSignIn = false
                    errorMessage = nil
                }
            }
        }
    }

    private func createCircle() {
        if SupabaseBootstrap.isConfigured, !authManager.isSignedIn {
            errorMessage = SupabaseSyncError.notSignedIn.localizedDescription
            showSignIn = true
            return
        }

        isCreating = true
        errorMessage = nil
        Task {
            do {
                let repo = CircleRepository(context: context)
                let circle = try await repo.createSynced(
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    currentUserDisplayName: displayName,
                    currentUserHandle: playerHandle,
                    currencyCode: CurrencyPreferences.normalizedCurrencyCode(currencyCode)
                )
                CircleCreatorStore.markCreator(circle.id)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isCreating = false
            }
        }
    }
}
