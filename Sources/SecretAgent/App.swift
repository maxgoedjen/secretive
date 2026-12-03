import Cocoa
import OSLog
import SecretKit
import SecureEnclaveSecretKit
import SmartCardSecretKit
import SecretAgentKit
import Brief
import Observation
import Common
import SwiftUI
import CertificateKit
import SettingsKit

@main
struct SecretAgent: App {

    @NSApplicationDelegateAdaptor private var appDelegate: SecretAgentAppDelegate

    @MainActor private let storeList: SecretStoreList = {
        let list = SecretStoreList()
        let cryptoKit = SecureEnclave.Store()
        let migrator = SecureEnclave.CryptoKitMigrator()
        try? migrator.migrate(to: cryptoKit)
        list.add(store: cryptoKit)
        list.add(store: SmartCard.Store())
        return list
    }()
    @MainActor private let certificateStore: CertificateStore = CertificateStore()

    private let updater = Updater(checkOnLaunch: true)
    private let notifier = Notifier()
    private let authenticationHandler = AuthenticationHandler(settingsStore: EnvironmentValues._settingsStore)
    private let publicKeyFileStoreController = PublicKeyFileStoreController(publicKeysURL: URL.publicKeyDirectory, certificatesURL: URL.certificatesDirectory)

    @Environment(\.openWindow) var openWindow

    private let logger = Logger(subsystem: "com.maxgoedjen.secretive.secretagent", category: "App")
    @SceneBuilder var body: some Scene {
        MenuBarExtra(isInserted: .constant(false)) {
            EmptyView()
        } label: {
            Image(systemName: "lock")
                .task {
                    await notifier.registerPersistenceHandler {
                        try await authenticationHandler.persistAuthentication(secret: $0, forDuration: $1)
                    }
                }
                .task {
                    let socketController = SocketController(path: URL.socketPath)
                    let agent = Agent(
                        storeList: storeList,
                        certificateStore: certificateStore,
                        authenticationHandler: authenticationHandler,
                        witness: notifier
                    )
                    for await session in socketController.sessions {
                        Task {
                            do {
                                let inputParser = try await XPCAgentInputParser()
                                let hosts = try? await XPCHostsfileReader().read()
                                for await message in session.messages {
                                    let request = try await inputParser.parse(data: message)
                                    let agentResponse = await agent.handle(request: request, provenance: session.provenance, hosts: hosts)
                                    try session.write(agentResponse)
                                }
                            } catch {
                                try? session.close()
                            }
                        }
                    }
                }
                .task {
                    try? publicKeyFileStoreController.generatePublicKeys(for: storeList.allSecrets, clear: true)
                    for await _ in NotificationCenter.default.notifications(named: .secretStoreReloaded) {
                        try? publicKeyFileStoreController.generatePublicKeys(for: storeList.allSecrets, clear: true)
                    }
                }
                .task {
                    let certsMigrator = CertificateMigrator(homeDirectory: URL.homeDirectory, certificateStore: certificateStore)
                    try? certsMigrator.migrate()
                    try? publicKeyFileStoreController.generateCertificates(for: certificateStore.certificates, clear: true)
                    for await _ in NotificationCenter.default.notifications(named: .certificateStoreReloaded) {
                        try? publicKeyFileStoreController.generateCertificates(for: certificateStore.certificates, clear: true)
                    }
                }
                .task {
                    authenticationHandler.setPendingRequestHandler { @MainActor in
                        openWindow(id: PendingRequestsView.windowID)
                    }

                }
                .task {
                    notifier.prompt()
                    _ = withObservationTracking {
                        updater.update
                    } onChange: { [updater, notifier] in
                        Task {
                            guard !updater.currentVersion.isTestBuild else { return }
                            await notifier.notify(update: updater.update!) { release in
                                await updater.ignore(release: release)
                            }
                        }
                    }
                }
        }
        // A single-instance scene: opening it again brings the existing window forward. With
        // WindowGroup, requests arriving together each opened their own copy of the window.
        Window(Text(.pendingRequestsWindowTitle), id: PendingRequestsView.windowID) {
            PendingRequestsView(authenticationHandler: authenticationHandler)
        }
        .windowStyle(.hiddenTitleBar)
        // Window may grow but not shrink below the view's minimum frame.
        .windowResizability(.contentMinSize)
        // Window stays above other app windows without taking keyboard focus from them.
        .windowLevel(.floating)
        .defaultLaunchBehavior(.suppressed)
        // A restored window would show requests from before the relaunch, which no longer exist.
        .restorationBehavior(.disabled)
    }

}

final class SecretAgentAppDelegate: NSObject, NSApplicationDelegate {

    // SwiftUI quits an app when the last window of a Window scene closes.
    // The agent must keep serving the socket after the pending-requests window closes.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

}

extension EnvironmentValues {

    @MainActor fileprivate static let _settingsStore = SettingsStore()
    @MainActor var settingsStore: SettingsStore {
        EnvironmentValues._settingsStore
    }

}
