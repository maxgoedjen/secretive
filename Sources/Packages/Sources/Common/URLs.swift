import Foundation
import SSHProtocolKit
import CertificateKit
import SecretKit

extension URL {

    public static var agentHomeURL: URL {
        URL(filePath: URL.homeDirectory.path(percentEncoded: false).replacingOccurrences(of: Bundle.hostBundleID, with: Bundle.agentBundleID))
    }

    public static var socketPath: String {
        #if DEBUG
        URL.agentHomeURL.appendingPathComponent("socket-debug.ssh").path(percentEncoded: false)
        #else
        URL.agentHomeURL.appendingPathComponent("socket.ssh").path(percentEncoded: false)
        #endif
    }

    public static var publicKeyDirectory: URL {
        agentHomeURL.appending(component: "PublicKeys")
    }

    public static var certificatesDirectory: URL {
        agentHomeURL.appending(component: "Certificates")
    }

    /// The path for a Secret's public key.
    /// - Parameter secret: The Secret to return the path for.
    /// - Returns: The path to the Secret's public key.
    /// - Warning: This method returning a path does not imply that a key has been written to disk already. This method only describes where it will be written to.
    public static func publicKeyPath<SecretType: Secret>(for secret: SecretType, in directory: URL) -> String {
        let keyWriter = OpenSSHPublicKeyWriter()
        let minimalHex = keyWriter.openSSHMD5Fingerprint(secret: secret).replacingOccurrences(of: ":", with: "")
        return directory.appending(component: "\(minimalHex).pub").path(percentEncoded: false)
    }

    /// The path for a certificate.
    /// - Parameter certificateID: The ID of the certificate to return the path for.
    /// - Returns: The path to the Certificate.
    /// - Warning: This method returning a path does not imply that a certificate has been written to disk already. This method only describes where it will be written to.
    public static func certificatePath(for certificateID: String, in directory: URL) -> String {
        return directory.appending(component: "\(certificateID)-cert.pub").path(percentEncoded: false)
    }

}

extension String {

    public var normalizedPathAndFolder: (String, String) {
        // All foundation-based normalization methods replace this with the container directly.
        let processedPath = replacingOccurrences(of: "~", with: "/Users/\(NSUserName())")
        let url = URL(filePath: processedPath)
        let folder = url.deletingLastPathComponent().path(percentEncoded: false)
        return (processedPath, folder)
    }

}

