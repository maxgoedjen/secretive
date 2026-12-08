import Foundation
import CryptoKit
import Testing
@testable import SecretKit
import SSHProtocolKit

@Suite struct OpenSSHPublicKeyWriterTests {

    let writer = OpenSSHPublicKeyWriter()

    @Test func ecdsa256MD5Fingerprint() {
        #expect(writer.openSSHMD5Fingerprint(secret:  Constants.ecdsa256Secret) == "dc:60:4d:ff:c2:d9:18:8b:2f:24:40:b5:7f:43:47:e5")
    }

    @Test func ecdsa256SHA256Fingerprint() {
        #expect(writer.openSSHSHA256Fingerprint(secret:  Constants.ecdsa256Secret) == "SHA256:/VQFeGyM8qKA8rB6WGMuZZxZLJln2UgXLk3F0uTF650")
    }

    @Test func ecdsa256PublicKey() {
        #expect(writer.openSSHString(secret:  Constants.ecdsa256Secret) ==
        "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBOVEjgAA5PHqRgwykjN5qM21uWCHFSY/Sqo5gkHAkn+e1MMQKHOLga7ucB9b3mif33MBid59GRK9GEPVlMiSQwo= test@example.com")
    }

    @Test func ecdsa256Hash() {
    #expect(writer.data(secret: Constants.ecdsa256Secret) == Data(base64Encoded: "AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBOVEjgAA5PHqRgwykjN5qM21uWCHFSY/Sqo5gkHAkn+e1MMQKHOLga7ucB9b3mif33MBid59GRK9GEPVlMiSQwo="))
    }

    @Test func ecdsa384MD5Fingerprint() {
        #expect(writer.openSSHMD5Fingerprint(secret:  Constants.ecdsa384Secret) == "66:e0:66:d7:41:ed:19:8e:e2:20:df:ce:ac:7e:2b:6e")
    }

    @Test func ecdsa384SHA256Fingerprint() {
        #expect(writer.openSSHSHA256Fingerprint(secret:  Constants.ecdsa384Secret) == "SHA256:GJUEymQNL9ymaMRRJCMGY4rWIJHu/Lm8Yhao/PAiz1I")
    }

    @Test func ecdsa384PublicKey() {
        #expect(writer.openSSHString(secret:  Constants.ecdsa384Secret) ==
                       "ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBG2MNc/C5OTHFE2tBvbZCVcpOGa8vBMquiTLkH4lwkeqOPxhi+PyYUfQZMTRJNPiTyWPoMBqNiCIFRVv60yPN/AHufHaOgbdTP42EgMlMMImkAjYUEv9DESHTVIs2PW1yQ== test@example.com")
    }

    @Test func ecdsa384Hash() {
        #expect(writer.data(secret: Constants.ecdsa384Secret) == Data(base64Encoded: "AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBG2MNc/C5OTHFE2tBvbZCVcpOGa8vBMquiTLkH4lwkeqOPxhi+PyYUfQZMTRJNPiTyWPoMBqNiCIFRVv60yPN/AHufHaOgbdTP42EgMlMMImkAjYUEv9DESHTVIs2PW1yQ=="))
    }

    @available(macOS 26.0, *)
    @Test func mldsa87ecdsa384Hash() throws {
        // The example key and SSHFP SHA256 record from draft-ietf-sshm-composite-sigs-01.
        let seed = Data([
            0x68, 0x92, 0xe5, 0xd6, 0x80, 0x2b, 0x31, 0xb0, 0xf8, 0xe2, 0xf1, 0xff, 0x55, 0x41, 0x84, 0xaa,
            0x0f, 0x2c, 0x54, 0x68, 0x8d, 0xa7, 0x59, 0x6c, 0x12, 0xc5, 0x55, 0x61, 0x7e, 0x7c, 0x8e, 0x54,
            0x95, 0x37, 0x4a, 0x69, 0xaa, 0xd6, 0x21, 0xa5, 0x35, 0x34, 0xd7, 0x11, 0xfc, 0x4c, 0x39, 0x4b,
            0xa4, 0x30, 0x35, 0x29, 0x98, 0x20, 0x91, 0xbf, 0xd2, 0x1a, 0xc4, 0x6a, 0x48, 0x92, 0xa2, 0xe3,
            0x4d, 0xa5, 0xe4, 0x37, 0x8a, 0x0c, 0x38, 0x51, 0xda, 0x64, 0x4e, 0x19, 0xbe, 0x64, 0xe6, 0xd2,
        ])
        let mldsa = try MLDSA87.PrivateKey(seedRepresentation: seed.prefix(32), publicKey: nil)
        let ecdsa = try P384.Signing.PrivateKey(rawRepresentation: seed.dropFirst(32))
        let secret = TestSecret(
            id: Data(),
            name: "Test Key (ML-DSA 87 + ECDSA 384)",
            publicKey: mldsa.publicKey.rawRepresentation + ecdsa.publicKey.x963Representation,
            attributes: Attributes(keyType: .mldsa87ecdsa384, authentication: .notRequiredWhileUnlocked, publicKeyAttribution: "test@example.com")
        )
        let hash = SHA256.hash(data: writer.data(secret: secret)).map {
            let hex = String($0, radix: 16)
            return hex.count == 1 ? "0" + hex : hex
        }.joined()
        #expect(hash == "db7feec102ec9bad805f2a068069c5a324ab928e9bca04ce20c4742c9b893cdd")
    }

}

extension OpenSSHPublicKeyWriterTests {

    enum Constants {
        static let ecdsa256Secret =  TestSecret(id: Data(), name: "Test Key (ECDSA 256)", publicKey: Data(base64Encoded: "BOVEjgAA5PHqRgwykjN5qM21uWCHFSY/Sqo5gkHAkn+e1MMQKHOLga7ucB9b3mif33MBid59GRK9GEPVlMiSQwo=")!, attributes: Attributes(keyType: KeyType(algorithm: .ecdsa, size: 256), authentication: .notRequiredWhileUnlocked, publicKeyAttribution: "test@example.com"))
        static let ecdsa384Secret = TestSecret(id: Data(), name: "Test Key (ECDSA 384)", publicKey: Data(base64Encoded: "BG2MNc/C5OTHFE2tBvbZCVcpOGa8vBMquiTLkH4lwkeqOPxhi+PyYUfQZMTRJNPiTyWPoMBqNiCIFRVv60yPN/AHufHaOgbdTP42EgMlMMImkAjYUEv9DESHTVIs2PW1yQ==")!, attributes: Attributes(keyType: KeyType(algorithm: .ecdsa, size: 384), authentication: .notRequiredWhileUnlocked, publicKeyAttribution: "test@example.com"))

    }

}
