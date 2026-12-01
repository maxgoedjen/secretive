import SwiftUI
import SecretKit
import SecretAgentKit
import SmartCardSecretKit
import Common
import ApplicationServices
import SettingsKit

struct PendingRequestsView: View {

    static let windowID = "pending-requests"

    private let authenticationHandler: any AuthenticationHandlerProtocol
    @Environment(\.dismissWindow) var dismiss
    @Environment(\.settingsStore) var settingsStore

    init(authenticationHandler: some AuthenticationHandlerProtocol) {
        self.authenticationHandler = authenticationHandler
    }

    var body: some View {
        ScrollView {
            Text(.pendingRequestDescription)
            ForEach(Array(authenticationHandler.batchableRequests.enumerated()), id: \.offset) { group in
                MultilineInfoView {
                    if let first = group.element.first {
                        HStack {
                            HStack {
                                if let iconURL = first.provenance.origin.iconURL {
                                    Image(nsImage: .init(byReferencing: iconURL))
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 50)
                                } else {
                                    Image(systemName: "app.grid")
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .fontWeight(.regular)
                                        .frame(width: 50)
                                }
                                VStack(alignment: .leading) {
                                    Text(first.provenance.origin.displayName)
                                        .font(.subheadline)
                                    Text(first.secret.name)
                                        .font(.headline)
                                    switch first.target {
                                    case .connection(let payload):
                                        if let host = payload.host {
                                            Text(.authContextConnectingToUsernameAndHost(username: payload.username, host: host))
                                                .font(.caption2)
                                        } else {
                                            Text(.authContextConnectingToUnknownHost)
                                                .font(.caption2)
                                        }
                                    case .signature(let payload):
                                        Text(.authContextSigningForNamespace(namespace: payload.namespace))
                                            .font(.caption2)
                                    default:
                                        EmptyView()
                                    }
                                }
                            }
                            Spacer()
                            VStack {
                                Button(.pendingRequestsReviewBatchButton) {
                                    Task {
                                        try? await authenticationHandler.requestAuthentication(for: Set(group.element))
                                    }
                                }
                                .buttonBorderShape(.capsule)
                                .primaryButton()
                            }
                        }
                    }
                } items: {
                    ForEach(Array(group.element.enumerated()), id: \.offset) { pending in
                        HStack {
                            Text(pending.element.provenance.date.formatted())
                            Spacer()
                            Button(.pendingRequestsReviewSingleButton) {
                                Task {
                                    try? await authenticationHandler.requestAuthentication(for: [pending.element])
                                }
                            }
                            .buttonBorderShape(.capsule)
                            .normalButton()
                        }
                    }

                }
            }
        }
        .safeAreaPadding(20)
        .frame(minWidth: 480, minHeight: 320)
        // Requests also leave the list without a button press (a client disconnects, or Touch ID
        // is cancelled). Close the window then, rather than leaving it open and empty.
        .onChange(of: authenticationHandler.batchableRequests.isEmpty, initial: true) { _, isEmpty in
            if isEmpty {
                dismiss()
            }
        }
        .onAppear {
            guard settingsStore.showDockItemWithPendingRequestsScreen else { return }
            var process = ProcessSerialNumber(highLongOfPSN: 0, lowLongOfPSN: UInt32(kCurrentProcess))
            unsafe TransformProcessType(&process, ProcessApplicationTransformState(kProcessTransformToForegroundApplication))
            NSApplication.shared.dockTile.showsApplicationBadge = true
            NSApplication.shared.dockTile.display()
            NSApplication.shared.requestUserAttention(.criticalRequest)
        }
        .onDisappear {
            guard settingsStore.showDockItemWithPendingRequestsScreen else { return }
            var process = ProcessSerialNumber(highLongOfPSN: 0, lowLongOfPSN: UInt32(kCurrentProcess))
            unsafe TransformProcessType(&process, ProcessApplicationTransformState(kProcessTransformToBackgroundApplication))
        }
    }

}

private struct TestHandler: AuthenticationHandlerProtocol {

    var batchableRequests: [[SignatureRequest]] = []

    func requestAuthentication(for requests: Set<SignatureRequest>) async throws {

    }

    func persistAuthentication<SecretType>(secret: SecretType, forDuration duration: TimeInterval) async throws where SecretType : Secret {

    }

    func setPendingRequestHandler(_ handler: @escaping () async throws -> Void) {

    }
    
    func authenticatedContext(for request: SignatureRequest, context: any AuthenticationContextProtocol) async throws -> (any AuthenticationContextProtocol)? {
        nil
    }

}


    #Preview {
        if #available(macOS 26.0, *) {
            ScrollView {
                MultilineInfoView {
                    HStack {
                        HStack {
                            Image("ghostty")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 50)
                            VStack(alignment: .leading) {
                                Text("Ghostty")
                                    .font(.subheadline)
                                Text("GitHub")
                                    .font(.headline)
                                Text("Authenticating git@github.com")
                                    .font(.caption2)
                            }
                        }
                        Spacer()
                        VStack {
                            Button("Review as Batch") {

                            }
                            .buttonBorderShape(.capsule)
                            .buttonStyle(.glassProminent)
                        }
                    }
                } items: {
                    ForEach(0..<2) { _ in
                        HStack {
                            Text("4:05 PM")
                            Spacer()
                            Button("Review") {

                            }
                            .buttonBorderShape(.capsule)
                            .buttonStyle(.glass)
                        }
                    }

                }
                MultilineInfoView {
                    HStack {
                        HStack {
                            Image("ghostty")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 50)
                            VStack(alignment: .leading) {
                                Text("Ghostty")
                                    .font(.subheadline)
                                Text("Git Signing")
                                    .font(.headline)
                                Text("Git Signature")
                                    .font(.caption2)
                            }
                        }
                        Spacer()
                        VStack {
                            Button("Review as Batch") {

                            }
                            .buttonBorderShape(.capsule)
                            .buttonStyle(.glassProminent)
                        }
                    }
                } items: {
                    ForEach(0..<2) { _ in
                        HStack {
                            Text("4:05 PM")
                            Spacer()
                            Button("Review") {

                            }
                            .buttonBorderShape(.capsule)
                            .buttonStyle(.glass)
                        }
                    }

                }

            }
            .padding()
            .formStyle(.grouped)
            .frame(minHeight: 700)
        }

    }
