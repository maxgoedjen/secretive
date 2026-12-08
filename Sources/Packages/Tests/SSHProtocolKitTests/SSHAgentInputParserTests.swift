import Foundation
import Testing
@testable import SSHProtocolKit
@testable import SecretKit

@Suite struct SSHAgentInputParserTests {

    @Test func sshConnectionPayloadECDSA() throws {
        let publicKey = Data(repeating: 0x11, count: 97)
        let publicKeyBlob = "ecdsa-sha2-nistp384".lengthAndData + "nistp384".lengthAndData + publicKey.lengthAndData
        let hostKey = Data(repeating: 0x22, count: 32)
        let hostKeyBlob = "ssh-ed25519".lengthAndData + hostKey.lengthAndData
        let payloadData = connectionPayloadData(
            username: "git",
            algorithm: "ecdsa-sha2-nistp384",
            publicKeyBlob: publicKeyBlob,
            hostKeyBlob: hostKeyBlob
        )

        let decoded = try SSHAgentInputParser().sshConnectionPayload(from: payloadData)
        #expect(decoded.username == "git")
        #expect(decoded.hasSignature == true)
        #expect(decoded.publicKeyAlgorithm == "ecdsa-sha2-nistp384")
        #expect(decoded.publicKey == publicKey)
        #expect(decoded.hostKey == hostKey)
    }

    @Test func sshConnectionPayloadRSA() throws {
        let n = Data(repeating: 0x55, count: 257)
        let publicKeyBlob = "ssh-rsa".lengthAndData + Data([0x01, 0x00, 0x01]).lengthAndData + n.lengthAndData
        let hostKeyBlob = "ssh-ed25519".lengthAndData + Data(repeating: 0x22, count: 32).lengthAndData
        let payloadData = connectionPayloadData(
            username: "git",
            algorithm: "rsa-sha2-512",
            publicKeyBlob: publicKeyBlob,
            hostKeyBlob: hostKeyBlob
        )

        let decoded = try SSHAgentInputParser().sshConnectionPayload(from: payloadData)
        #expect(decoded.publicKey == n)
    }

    @Test(arguments: ["ssh-mldsa-65", "ssh-mldsa-87", "ssh-ed25519"])
    func sshConnectionPayloadTwoChunkKey(algorithm: String) throws {
        let publicKey = Data(repeating: 0x33, count: 64)
        let publicKeyBlob = algorithm.lengthAndData + publicKey.lengthAndData
        let hostKey = Data(repeating: 0x44, count: 32)
        let hostKeyBlob = "ssh-ed25519".lengthAndData + hostKey.lengthAndData
        let payloadData = connectionPayloadData(
            username: "alice",
            algorithm: algorithm,
            publicKeyBlob: publicKeyBlob,
            hostKeyBlob: hostKeyBlob
        )

        let decoded = try SSHAgentInputParser().sshConnectionPayload(from: payloadData)
        #expect(decoded.username == "alice")
        #expect(decoded.hasSignature == true)
        #expect(decoded.publicKeyAlgorithm == algorithm)
        #expect(decoded.publicKey == publicKey)
        #expect(decoded.hostKey == hostKey)
    }

    @Test func sshConnectionPayloadCompositeKeyMatchesSecretLayout() throws {
        let mldsa = Data(repeating: 0x66, count: 2592)
        let ecdsa = Data([0x04] + Array(repeating: UInt8(0x77), count: 96))
        let publicKeyBlob = "ssh-mldsa87-p384".lengthAndData + (mldsa + ecdsa.lengthAndData).lengthAndData
        let hostKeyBlob = "ssh-ed25519".lengthAndData + Data(repeating: 0x22, count: 32).lengthAndData
        let payloadData = connectionPayloadData(
            username: "alice",
            algorithm: "ssh-mldsa87-p384",
            publicKeyBlob: publicKeyBlob,
            hostKeyBlob: hostKeyBlob
        )

        let decoded = try SSHAgentInputParser().sshConnectionPayload(from: payloadData)
        #expect(decoded.publicKey == mldsa + ecdsa)
    }

    @Test func compositePublicKeyRejectsMalformedInput() {
        let parser = SSHAgentInputParser()
        let mldsa = Data(repeating: 0x66, count: 2592)
        let validEcdsa = Data([0x04] + Array(repeating: UInt8(0x77), count: 96))
        #expect(throws: OpenSSHReaderError.self) { try parser.compositeMLDSA87P384PublicKey(from: mldsa) }
        #expect(throws: OpenSSHReaderError.self) { try parser.compositeMLDSA87P384PublicKey(from: mldsa + Data().lengthAndData) }
        #expect(throws: OpenSSHReaderError.self) { try parser.compositeMLDSA87P384PublicKey(from: mldsa + Data([0x01]).lengthAndData) }
        #expect(throws: OpenSSHReaderError.self) {
            try parser.compositeMLDSA87P384PublicKey(from: mldsa + validEcdsa.lengthAndData + Data([0x02]))
        }
    }

}

private extension SSHAgentInputParserTests {

    func connectionPayloadData(
        username: String,
        algorithm: String,
        publicKeyBlob: Data,
        hostKeyBlob: Data
    ) -> Data {
        var data = Data()
        data.append(Data(repeating: 0xaa, count: 32).lengthAndData) // session id
        data.append(50) // SSH2_MSG_USERAUTH_REQUEST
        data.append(username.lengthAndData)
        data.append("ssh-connection".lengthAndData)
        data.append("publickey-hostbound-v00@openssh.com".lengthAndData)
        data.append(1) // hasSignature
        data.append(algorithm.lengthAndData)
        data.append(publicKeyBlob.lengthAndData)
        data.append(hostKeyBlob.lengthAndData)
        return data
    }

}
