import Foundation
import OSLog
import SecretKit

/// A controller that manages socket configuration and request dispatching.
public struct SocketController {

    /// A stream of Sessions. Each session represents one connection to a class communicating with the socket. Multiple Sessions may be active simultaneously.
    public let sessions: AsyncStream<Session>

    /// A continuation to create new sessions.
    private let sessionsContinuation: AsyncStream<Session>.Continuation

    /// The active SocketPort. Must be retained to be kept valid.
    private let port: SocketPort

    /// The FileHandle for the main socket.
    private let fileHandle: FileHandle
    
    /// Logger for the socket controller.
    private let logger = Logger(subsystem: "com.maxgoedjen.secretive.secretagent", category: "SocketController")

    /// Tracer which determines who originates a socket connection.
    private let requestTracer = SigningRequestTracer()

    /// Initializes a socket controller with a specified path.
    /// - Parameter path: The path to use as a socket.
    public init(path: String) {
        (sessions, sessionsContinuation) = AsyncStream<Session>.makeStream()
        logger.debug("Socket controller setting up at \(path)")
        if let _ = try? FileManager.default.removeItem(atPath: path) {
            logger.debug("Socket controller removed existing socket")
        }
        let exists = FileManager.default.fileExists(atPath: path)
        assert(!exists)
        logger.debug("Socket controller path is clear")
        port = SocketPort(path: path)
        fileHandle = FileHandle(fileDescriptor: port.socket, closeOnDealloc: true)
        Task { @MainActor [fileHandle, sessionsContinuation, logger] in
            // Create the sequence before triggering the notification to
            // ensure it will not be missed.
            let connectionAcceptedNotifications = NotificationCenter.default.notifications(named: .NSFileHandleConnectionAccepted, object: fileHandle)

            fileHandle.acceptConnectionInBackgroundAndNotify()

            for await notification in connectionAcceptedNotifications {
                logger.debug("Socket controller accepted connection")
                guard let new = notification.userInfo?[NSFileHandleNotificationFileHandleItem] as? FileHandle else { continue }
                let session = Session(fileHandle: new)
                sessionsContinuation.yield(session)
                fileHandle.acceptConnectionInBackgroundAndNotify()
            }
        }
        logger.debug("Socket listening at \(path)")
    }

}

extension SocketController {
    
    /// A session represents a connection that has been established between the two ends of the socket.
    public struct Session: Sendable {
        
        /// Data received by the socket.
        private let messages: AsyncStream<Data>

        /// The provenance of the process that established the session.
        public let provenance: SigningRequestProvenance
        
        /// A FileHandle used to communicate with the socket.
        private let fileHandle: FileHandle

        /// A continuation for issuing new messages.
        private let messagesContinuation: AsyncStream<Data>.Continuation

        /// Finishes when the client disconnects or the session is closed.
        private let closedSignal: AsyncStream<Void>

        /// A continuation for finishing ``closedSignal``.
        private let closedContinuation: AsyncStream<Void>.Continuation

        /// A logger for the session.
        private let logger = Logger(subsystem: "com.maxgoedjen.secretive.secretagent", category: "Session")
        
        /// Initializes a new Session.
        /// - Parameter fileHandle: The FileHandle used to communicate with the socket.
        init(fileHandle: FileHandle) {
            self.fileHandle = fileHandle
            provenance = SigningRequestTracer().provenance(from: fileHandle)
            (messages, messagesContinuation) = AsyncStream.makeStream()
            (closedSignal, closedContinuation) = AsyncStream.makeStream()
            // A response written after the client has gone must fail with an error. By default the
            // write raises SIGPIPE, which terminates the agent and every other pending request.
            // SO_NOSIGPIPE can't be used instead: setsockopt fails with EINVAL if the client has
            // already closed. Ignoring the signal is process-wide, so repeating it per session is harmless.
            signal(SIGPIPE, SIG_IGN)
            Task { @MainActor [messagesContinuation, closedContinuation, logger] in
                // Create the sequence before triggering the notification to
                // ensure it will not be missed.
                let dataAvailableNotifications = NotificationCenter.default.notifications(named: .NSFileHandleDataAvailable, object: fileHandle)

                fileHandle.waitForDataInBackgroundAndNotify()

                for await _ in dataAvailableNotifications {
                    let data = fileHandle.availableData
                    guard !data.isEmpty else {
                        logger.debug("Socket controller received empty data, ending continuation.")
                        messagesContinuation.finish()
                        // End-of-file only means the client has nothing more to send. A client that
                        // half-closed its socket still waits for the answer, so treat it as gone only
                        // if the socket can no longer be written to: an empty send then fails with EPIPE.
                        if send(fileHandle.fileDescriptor, nil, 0, 0) < 0 {
                            closedContinuation.finish()
                            try? fileHandle.close()
                        }
                        return
                    }
                    messagesContinuation.yield(data)
                    logger.debug("Socket controller yielded data.")
                    // Keep reading while the request is handled, so a client that disconnects while
                    // its request waits (for example for approval) is noticed straight away.
                    fileHandle.waitForDataInBackgroundAndNotify()
                }
            }
        }
        
        /// Writes new data to the socket.
        /// - Parameter data: The data to write.
        @MainActor private func write(_ data: Data) throws {
          try fileHandle.write(contentsOf: data)
        }
        
        /// Answers each message from the client with `respond`, until the client disconnects, then
        /// closes the session.
        ///
        /// A disconnect cancels the message being answered, so a request waiting for approval is
        /// withdrawn instead of staying pending. Its response is not written.
        /// - Parameter respond: Produces the response to one message. Throwing ends the session.
        public func serve(_ respond: sending @escaping (Data) async throws -> Data) async {
            let answering = Task {
                do {
                    for await message in messages {
                        let response = try await respond(message)
                        guard !Task.isCancelled else { return }
                        try await write(response)
                    }
                } catch {
                    logger.debug("Session ended with error: \(error.localizedDescription, privacy: .public)")
                }
            }
            let watching = Task {
                for await _ in closedSignal {}
                answering.cancel()
            }
            // Both tasks end before serve returns: the watcher cancels the answering task on a
            // disconnect, and is itself cancelled when answering ends first.
            await answering.value
            watching.cancel()
            try? close()
        }

        /// Closes the socket and cleans up resources.
        public func close() throws {
            logger.debug("Session closed.")
            messagesContinuation.finish()
            closedContinuation.finish()
            try fileHandle.close()
        }

    }

}

private extension SocketPort {

    convenience init(path: String) {
        var addr = sockaddr_un()

        let length = withUnsafeMutablePointer(to: &addr.sun_path.0) { pointer in
            path.withCString { cstring in
                let len = unsafe strlen(cstring)
                unsafe strncpy(pointer, cstring, len)
                return len
            }
        }
        // This doesn't seem to be _strictly_ neccessary with SocketPort.
        // but just for good form.
        addr.sun_family = sa_family_t(AF_UNIX)
        // This mirrors the SUN_LEN macro format.
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size - MemoryLayout.size(ofValue: addr.sun_path) + length)

        let data = unsafe Data(bytes: &addr, count: MemoryLayout<sockaddr_un>.size)
        self.init(protocolFamily: AF_UNIX, socketType: SOCK_STREAM, protocol: 0, address: data)!
    }

}
