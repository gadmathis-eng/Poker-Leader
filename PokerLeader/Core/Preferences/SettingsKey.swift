import Foundation

/// `UserDefaults` keys read by more than one type. A key owned by a single
/// type stays private to that type.
enum SettingsKey {
    static let displayName = "displayName"
    static let playerHandle = "playerHandle"
    static let countryCode = "countryCode"
    static let preferredCurrencyCode = "preferredCurrencyCode"
    static let appAppearance = "appAppearance"
    static let personalSessionCurrencyCode = "personalSessionCurrencyCode"
    static let personalBuyInCurrencyCode = "personalBuyInCurrencyCode"
    static let personalBuyInAmount = "personalBuyInAmount"
    static let personalTableSeat = "personalTableSeat"
    static let dismissedNotificationKeys = "dismissedNotificationKeys"
    static let activeTableInviteCode = "activeTableInviteCode"
    static let tablePlayerKey = "tablePlayerKey"
    static let paymentHandles = "paymentHandles"
}
