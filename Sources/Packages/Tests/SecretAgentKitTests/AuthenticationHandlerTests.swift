import Testing
import Foundation
import LocalAuthentication
import SecretKit
import SecretAgentKit
import SSHProtocolKit

public struct TestSecret: Secret {

    public let id = UUID()
    public let name = "Test"
    public let publicKey = Data()
    public var attributes: Attributes

}

@MainActor final class TestContext: @preconcurrency AuthenticationContextProtocol, Sendable {

    let id = UUID()
    private var testEvaluationResult: Bool

    private(set) var canceled: Bool
    private(set) var evaluationResult: Bool? = nil

    let approval: ApprovalMode
    let secret: AnySecret
    let laContext: LAContext? = nil

    enum ApprovalMode {
        case manual
        case duration(Duration)
    }

    init(authenticationRequirement: AuthenticationRequirement, testEvaluationResult: Bool, approval: ApprovalMode = .manual) {
        self.canceled = false
        self.testEvaluationResult = testEvaluationResult
        self.secret = AnySecret(TestSecret(attributes: .init(keyType: .ecdsa256, authentication: authenticationRequirement)))
        self.approval = approval
    }

    nonisolated func valid(for request: SecretKit.SignatureRequest) -> Bool {
        true
    }

    func evaluate(requireBiometrics: Bool) async throws -> Bool {
        if case let .duration(duration) = approval {
            try await Task.sleep(for: duration)
        } else {
            while true {
                try await Task.sleep(for: .milliseconds(10))
                guard !canceled else { return false }
            }
        }
        guard !canceled else { return false }
        evaluationResult = testEvaluationResult
        return testEvaluationResult
    }
    
    func cancel() async {
        assert(!canceled)
        assert(evaluationResult == nil)
        canceled = true
    }


}

@MainActor @Suite struct AuthenticationHandlerTests {

    let handler = AuthenticationHandler(settingsStore: .init())

    @Test func singleImmediatelyRequests() async throws {
        var calledPresentPending = false
        handler.setPendingRequestHandler {
            calledPresentPending = true
        }
        let context = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true, approval: .duration(.zero))
        _ = try await handler.authenticatedContext(for: .init(secret: .init(context.secret), provenance: .test, target: nil), context: context)
        #expect(context.evaluationResult == true)
        #expect(!calledPresentPending)
    }

    @Test func sequentialRequestsDoNotBlock() async throws {
        var calledPresentPending = false
        handler.setPendingRequestHandler {
            calledPresentPending = true
        }
        let context = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true, approval: .duration(.milliseconds(1)))
        _ = try await handler.authenticatedContext(for: .init(secret: .init(context.secret), provenance: .test, target: nil), context: context)
        #expect(context.evaluationResult == true)
        let second = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true, approval: .duration(.milliseconds(1)))
        _ = try await handler.authenticatedContext(for: .init(secret: .init(second.secret), provenance: .test, target: nil), context: second)
        #expect(context.evaluationResult == true)
        #expect(second.evaluationResult == true)
        #expect(!calledPresentPending)
    }

    @Test func secondRetractsAndPresentsBatch() async throws {
        var calledPresentPending = false
        handler.setPendingRequestHandler {
            calledPresentPending = true
        }
        let contextA = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true)
        let contextB = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true)
        Task {
            _ = try? await handler.authenticatedContext(for: .init(secret: .init(contextA.secret), provenance: .test, target: nil), context: contextA)
        }
        Task {
            _ = try? await handler.authenticatedContext(for: .init(secret: .init(contextB.secret), provenance: .test, target: nil), context: contextB)
        }
        #expect(contextA.evaluationResult == nil)
        #expect(contextB.evaluationResult == nil)
        await Task.yield()
        #expect(contextA.canceled)
        #expect(calledPresentPending)
    }

    @Test func authRequiredDoesNotBlockNoAuthRequired() async throws {
        var calledPresentPending = false
        handler.setPendingRequestHandler {
            calledPresentPending = true
        }
        let contextA = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true, approval: .manual)
        let contextB = TestContext(authenticationRequirement: .notRequiredWhileUnlocked, testEvaluationResult: true)
        var unauthenticatedResult = false
        Task {
            Task {
                _ = try? await handler.authenticatedContext(for: .init(secret: .init(contextB.secret), provenance: .test, target: nil), context: contextB)
                unauthenticatedResult = true
            }
            _ = try? await handler.authenticatedContext(for: .init(secret: .init(contextA.secret), provenance: .test, target: nil), context: contextA)
        }
        try await Task.sleep(for: .milliseconds(10))
        #expect(contextA.evaluationResult == nil)
        #expect(unauthenticatedResult)
        #expect(!contextA.canceled)
        #expect(!contextB.canceled)
        #expect(!calledPresentPending)
    }

    @Test func batchDoesNotBlockNoAuthRequired() async throws {
        var calledPresentPending = false
        handler.setPendingRequestHandler {
            calledPresentPending = true
        }
        let contextA = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true)
        let contextB = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true)
        let contextC = TestContext(authenticationRequirement: .notRequiredWhileUnlocked, testEvaluationResult: true)
        Task {
            _ = try? await handler.authenticatedContext(for: .init(secret: .init(contextA.secret), provenance: .test, target: nil), context: contextA)
        }
        Task {
            _ = try? await handler.authenticatedContext(for: .init(secret: .init(contextB.secret), provenance: .test, target: nil), context: contextB)
        }
        #expect(contextA.evaluationResult == nil)
        #expect(contextB.evaluationResult == nil)
        await Task.yield()
        #expect(contextA.canceled)
        #expect(calledPresentPending)
        _ = try? await handler.authenticatedContext(for: .init(secret: .init(contextC.secret), provenance: .test, target: nil), context: contextA)
        #expect(contextA.evaluationResult == nil)
        #expect(contextB.evaluationResult == nil)
    }

    @Test func batching() async throws {

    }

    // The agent cancels a request when its client disconnects. Its Touch ID prompt must close,
    // and the request must leave the pending list.
    @Test func cancelledIndividualRequestDismissesPrompt() async throws {
        let context = TestContext(authenticationRequirement: .presenceRequired, testEvaluationResult: true)
        let request = SignatureRequest(secret: .init(context.secret), provenance: .test, target: nil)
        let task = Task { try await handler.authenticatedContext(for: request, context: context) }
        try await waitUntil { !handler.batchableRequests.isEmpty }
        task.cancel()
        try await waitUntil { context.canceled }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(handler.batchableRequests.isEmpty)
    }

    /// Waits until `condition` holds, and records an issue if it doesn't within `timeout`.
    private func waitUntil(timeout: Duration = .seconds(2), _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            guard ContinuousClock.now < deadline else {
                Issue.record("Condition not met within \(timeout)")
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

}
