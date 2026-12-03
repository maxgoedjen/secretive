import Foundation
import Testing
import SecretKit

@Suite struct BatchIDTests {

    let secret = AnySecret(TestSecret(attributes: .init(keyType: .ecdsa256, authentication: .presenceRequired)))

    func connection(user: String, hostKey: String) -> SignatureRequest {
        let payload = SigningRequestTarget.ConnectionPayload(
            username: user,
            hasSignature: true,
            publicKeyAlgorithm: "ecdsa-sha2-nistp256",
            publicKey: Data(),
            hostKey: Data(hostKey.utf8),
            host: hostKey
        )
        return SignatureRequest(secret: secret, provenance: .test, target: .connection(payload))
    }

    @Test(arguments: [false, true]) func sameHostSharesBatch(ignoringHost: Bool) {
        let first = connection(user: "deploy", hostKey: "host-a")
        let second = connection(user: "deploy", hostKey: "host-a")
        #expect(first.batchID(ignoringHost: ignoringHost) == second.batchID(ignoringHost: ignoringHost))
    }

    @Test func differentHostsShareBatchOnlyWhenIgnoringHost() {
        let first = connection(user: "deploy", hostKey: "host-a")
        let second = connection(user: "deploy", hostKey: "host-b")
        #expect(first.batchID(ignoringHost: false) != second.batchID(ignoringHost: false))
        #expect(first.batchID(ignoringHost: true) == second.batchID(ignoringHost: true))
    }

    @Test func differentUsersStayInSeparateBatches() {
        let first = connection(user: "deploy", hostKey: "host-a")
        let second = connection(user: "root", hostKey: "host-b")
        #expect(first.batchID(ignoringHost: true) != second.batchID(ignoringHost: true))
    }

    @Test(arguments: [false, true]) func requestsWithoutTargetAreNeverBatched(ignoringHost: Bool) {
        let first = SignatureRequest(secret: secret, provenance: .test, target: nil)
        let second = SignatureRequest(secret: secret, provenance: .test, target: nil)
        #expect(first.batchID(ignoringHost: ignoringHost) != second.batchID(ignoringHost: ignoringHost))
    }

}
