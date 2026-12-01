import XCTest
@testable import PokerLeader

@MainActor
final class DuplicateMemberTests: XCTestCase {
    func testPlaceholderIsRemovedWhenTheRealCurrentUserIsAlreadyInTheCircle() {
        let mathis = MemberModel(displayName: "mathis Gad", initial: "M", handle: "@mathisgad")
        let placeholder = MemberModel(displayName: "Your name", initial: "Y", isCurrentUser: true)
        let testAccount = MemberModel(displayName: "test 1", initial: "T", handle: "@test1", isCurrentUser: true)

        let duplicates = CircleRepository.duplicatePlaceholderMembers(in: [mathis, placeholder, testAccount])

        XCTAssertEqual(duplicates.map(\.id), [placeholder.id])
    }

    func testPlaceholderStaysWhenItIsTheOnlyCurrentUser() {
        let placeholder = MemberModel(displayName: "Your name", initial: "Y", isCurrentUser: true)
        let friend = MemberModel(displayName: "test 1", initial: "T", handle: "@test1")

        XCTAssertTrue(CircleRepository.duplicatePlaceholderMembers(in: [placeholder, friend]).isEmpty)
    }

    func testSignedInHandleMatchesTheExistingMember() {
        let testAccount = MemberModel(displayName: "test 1", initial: "T", handle: "@test1")

        XCTAssertTrue(
            CircleRepository.matchesSignedInUser(testAccount, displayName: "Your name", handle: "@test1")
        )
    }
}
