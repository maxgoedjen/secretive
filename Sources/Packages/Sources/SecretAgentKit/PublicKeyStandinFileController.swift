import Foundation
import OSLog
import SecretKit
import SSHProtocolKit
import CertificateKit
import Common

/// Controller responsible for writing public keys to disk, so that they're easily accessible by scripts.
public final class PublicKeyFileStoreController: Sendable {

    private let logger = Logger(subsystem: "com.maxgoedjen.secretive.secretagent", category: "PublicKeyFileStoreController")
    private let publicKeysURL: URL
    private let certificatesURL: URL
    private let keyWriter = OpenSSHPublicKeyWriter()

    /// Initializes a PublicKeyFileStoreController.
    public init(publicKeysURL: URL, certificatesURL: URL) {
        self.publicKeysURL = publicKeysURL
        self.certificatesURL = certificatesURL
    }

    /// Writes out the keys specified to disk.
    /// - Parameter secrets: The Secrets to generate keys for.
    /// - Parameter clear: Whether or not untracked `.pub` files in the directory should be removed. Legacy `-cert.pub` files, other files and subdirectories are kept.
    public func generatePublicKeys(for secrets: [AnySecret], clear: Bool = false) throws {
        logger.log("Writing public keys to disk")
        let keyPaths = secrets.map { (secret: $0, path: URL.publicKeyPath(for: $0, in: publicKeysURL)) }
        if clear {
            let validFileNames = Set(keyPaths.map { URL(filePath: $0.path).lastPathComponent })
            // Leave legacy `-cert.pub` files in PublicKeys for CertificateMigrator to migrate and delete.
            removeUntrackedFiles(in: publicKeysURL, keepingFileNames: validFileNames) {
                $0.hasSuffix(".pub") && !$0.hasSuffix("-cert.pub")
            }
        }
        do {
            try FileManager.default.createDirectory(at: publicKeysURL, withIntermediateDirectories: true, attributes: nil)
        } catch {
            logger.error("Failed to create public keys directory: \(error.localizedDescription)")
            throw error
        }
        for (secret, path) in keyPaths {
            let data = Data(keyWriter.openSSHString(secret: secret).utf8)
            FileManager.default.createFile(atPath: path, contents: data, attributes: nil)
        }
        logger.log("Finished writing public keys")
    }

    /// Writes out the certificates specified to disk.
    /// - Parameter certificates: The Certificates to generate files for.
    /// - Parameter clear: Whether or not untracked `-cert.pub` files in the directory should be removed. Other files and subdirectories are kept.
    public func generateCertificates(for certificates: [Certificate], clear: Bool = false) throws {
        logger.log("Writing certificates to disk")
        let certPaths = certificates.map { (certificate: $0, path: URL.certificatePath(for: $0.id, in: certificatesURL)) }
        if clear {
            let validFileNames = Set(certPaths.map { URL(filePath: $0.path).lastPathComponent })
            removeUntrackedFiles(in: certificatesURL, keepingFileNames: validFileNames) { $0.hasSuffix("-cert.pub") }
        }
        do {
            try FileManager.default.createDirectory(at: certificatesURL, withIntermediateDirectories: true, attributes: nil)
        } catch {
            logger.error("Failed to create certificates directory: \(error.localizedDescription)")
            throw error
        }
        for (certificate, path) in certPaths {
            FileManager.default.createFile(atPath: path, contents: certificate.rawData, attributes: nil)
        }
        logger.log("Finished writing certificates")
    }

    /// Removes files this controller would write (as judged by `isManagedFileName`) that aren't in `validFileNames`.
    /// Subdirectories and files with other names are left alone, since they may belong to the user.
    private func removeUntrackedFiles(
        in directory: URL,
        keepingFileNames validFileNames: Set<String>,
        removingOnly isManagedFileName: (String) -> Bool
    ) {
        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(
                at: directory.resolvingSymlinksInPath(),
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            logger.error("Failed to list directory \(directory.lastPathComponent): \(error.localizedDescription)")
            return
        }

        for url in contents {
            let fileName = url.lastPathComponent
            guard isManagedFileName(fileName), !validFileNames.contains(fileName) else { continue }
            // Skip directories, and entries whose type can't be read. A symlink reports its own type, so only the link is removed.
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == false else { continue }
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                logger.error("Failed to remove untracked item \(fileName): \(error.localizedDescription)")
            }
        }
    }

}
