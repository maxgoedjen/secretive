import Foundation
import Testing
@testable import SecretAgentKit

@Suite struct SessionTests {

    /// Returns the agent's and the client's end of a connected socket pair.
    func connectedPair() throws -> (agent: FileHandle, client: FileHandle) {
        var fds: [Int32] = [0, 0]
        guard unsafe socketpair(AF_UNIX, SOCK_STREAM, 0, &fds) == 0 else { throw POSIXError(.EIO) }
        return (FileHandle(fileDescriptor: fds[0], closeOnDealloc: true), FileHandle(fileDescriptor: fds[1], closeOnDealloc: true))
    }

    // A client that gives up while its request waits for approval must withdraw that request.
    // serve can only return before the 10 s answer if the disconnect cancelled it.
    @Test func disconnectCancelsMessageBeingAnswered() async throws {
        let (agent, client) = try connectedPair()
        let session = SocketController.Session(fileHandle: agent)
        let (started, startedContinuation) = AsyncStream<Void>.makeStream()
        let serving = Task {
            await session.serve { _ in
                startedContinuation.yield()
                try await Task.sleep(for: .seconds(10))
                return Data("late".utf8)
            }
        }
        try client.write(contentsOf: Data("request".utf8))
        for await _ in started { break }
        let disconnected = ContinuousClock.now
        try client.close()
        await serving.value
        #expect(ContinuousClock.now - disconnected < .seconds(2))
    }

    // A client may close its sending side after the request and still wait for the answer.
    // That end-of-file must not count as a disconnect.
    @Test func halfClosedClientStillGetsAnswer() async throws {
        let (agent, client) = try connectedPair()
        let session = SocketController.Session(fileHandle: agent)
        let serving = Task {
            await session.serve { message in
                try await Task.sleep(for: .milliseconds(100))
                return Data("re:".utf8) + message
            }
        }
        try client.write(contentsOf: Data("ping".utf8))
        guard shutdown(client.fileDescriptor, SHUT_WR) == 0 else { throw POSIXError(.EIO) }
        #expect(client.availableData == Data("re:ping".utf8))
        await serving.value
    }

    // Once a session exists, writing to a client that has gone must fail with an error. If it
    // raised SIGPIPE instead, the whole test process would exit here.
    @Test func sessionMakesWritesToClosedClientThrow() throws {
        let (agent, _) = try connectedPair()
        _ = SocketController.Session(fileHandle: agent)
        // A separate pair, so the session's own read of end-of-file can't close the handle first.
        let (writer, reader) = try connectedPair()
        try reader.close()
        #expect(throws: (any Error).self) {
            try writer.write(contentsOf: Data("late".utf8))
        }
    }

}
