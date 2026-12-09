import Foundation
import Testing
import EFDomain
import EFData

// STORY-074: the codes the mock hands out must be codes a `FriendLink` accepts (letters and digits), or no link of the
// demo would open. Resets, old codes and the pseudo-free code are already pinned in MockSocialServiceProfileTests.

@MainActor
@Suite struct MockSocialServiceFriendCodeTests {
    @Test func everyCodeOfTheDemoIsALinkCode() async throws {
        let (device, me) = try await deviceWithProfile()
        let reset = try await device.service.resetFriendCode()

        let codes = try demoPeople().map(\.friendCode) + [me.friendCode, reset.friendCode]

        for code in codes {
            #expect(FriendLink(code: code)?.code == code, "\(code)")
        }
    }
}
