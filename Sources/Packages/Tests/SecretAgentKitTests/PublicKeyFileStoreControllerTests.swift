import Foundation
import Testing
@testable import SecretKit
@testable import SecretAgentKit

@Suite final class PublicKeyFileStoreControllerTests {

    private let root = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    private var publicKeys: URL { root.appending(component: "PublicKeys") }
    private var certificates: URL { root.appending(component: "Certificates") }
    private var controller: PublicKeyFileStoreController {
        PublicKeyFileStoreController(publicKeysURL: publicKeys, certificatesURL: certificates)
    }

    init() throws {
        try FileManager.default.createDirectory(at: publicKeys, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: certificates, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    @Test func clearingPublicKeysRemovesOnlyStalePubFiles() throws {
        try createFile("stale.pub", in: publicKeys)
        try createFile("legacy-cert.pub", in: publicKeys)
        try createFile("notes.txt", in: publicKeys)
        try FileManager.default.createDirectory(at: publicKeys.appending(component: "backup.pub"), withIntermediateDirectories: false)
        try createFile("kept.pub", in: publicKeys.appending(component: "backup.pub"))

        try controller.generatePublicKeys(for: [AnySecret(AgentTests.Constants.Secrets.ecdsa256Secret)], clear: true)

        let names = try contents(of: publicKeys)
        #expect(!names.contains("stale.pub"))
        #expect(names.isSuperset(of: ["legacy-cert.pub", "notes.txt", "backup.pub"]))
        #expect(try contents(of: publicKeys.appending(component: "backup.pub")) == ["kept.pub"])
        // The tracked key file was written alongside the kept items.
        #expect(names.count == 4)
    }

    @Test func clearingRemovesSymlinkWithoutFollowingIt() throws {
        let target = root.appending(component: "Elsewhere")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try createFile("keep.txt", in: target)
        try FileManager.default.createSymbolicLink(at: publicKeys.appending(component: "linked.pub"), withDestinationURL: target)

        try controller.generatePublicKeys(for: [], clear: true)

        #expect(try contents(of: publicKeys).isEmpty)
        #expect(try contents(of: target) == ["keep.txt"])
    }

    @Test func clearingCertificatesRemovesOnlyStaleCertFiles() throws {
        try createFile("old-cert.pub", in: certificates)
        try createFile("user.pub", in: certificates)
        try FileManager.default.createDirectory(at: certificates.appending(component: "archive-cert.pub"), withIntermediateDirectories: false)

        try controller.generateCertificates(for: [], clear: true)

        #expect(try contents(of: certificates) == ["archive-cert.pub", "user.pub"])
    }

    private func createFile(_ name: String, in directory: URL) throws {
        try Data("test".utf8).write(to: directory.appending(component: name))
    }

    private func contents(of directory: URL) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)))
    }

}
