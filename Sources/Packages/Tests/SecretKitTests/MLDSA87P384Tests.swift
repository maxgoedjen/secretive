import Foundation
import CryptoKit
import Testing
@testable import SecretKit
@testable import SecureEnclaveSecretKit

@Suite struct MLDSA87P384Tests {

    @Test func keyTypeProperties() {
        #expect(KeyType.mldsa87ecdsa384.description == "mldsa-87+ecdsa-384")
        #expect(KeyType.mldsa87ecdsa384.secAttrKeyType == nil)
    }

    @Test func keyTypePersistedEncodingIsStable() throws {
        // Stored secrets carry this exact form in their keychain attributes.
        let persisted = #"{"algorithm":{"mldsaEcdsa384":{}},"size":87}"#
        #expect(try JSONDecoder().decode(KeyType.self, from: Data(persisted.utf8)) == .mldsa87ecdsa384)

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(String(decoding: try encoder.encode(KeyType.mldsa87ecdsa384), as: UTF8.self) == persisted)
    }

    @available(macOS 26.0, *)
    @Test func messageRepresentativeMatchesSpec() {
        // Input message and SHA-512 digest from draft-ietf-lamps-pq-composite-sigs Appendix D.
        let input = Data([0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09])
        let expectedHash = Data([
            0x0f, 0x89, 0xee, 0x1f, 0xcb, 0x7b, 0x0a, 0x4f, 0x78, 0x09, 0xd1, 0x26, 0x7a, 0x02, 0x97, 0x19,
            0x00, 0x4c, 0x5a, 0x5e, 0x5e, 0xc3, 0x23, 0xa7, 0xc3, 0x52, 0x3a, 0x20, 0x97, 0x4f, 0x9a, 0x3f,
            0x20, 0x2f, 0x56, 0xfa, 0xdb, 0xa4, 0xcd, 0x9e, 0x8d, 0x65, 0x4a, 0xb9, 0xf2, 0xe9, 0x6d, 0xc5,
            0xc7, 0x95, 0xea, 0x17, 0x6f, 0xa2, 0x0e, 0xde, 0x8d, 0x85, 0x4c, 0x34, 0x2f, 0x90, 0x35, 0x33,
        ])
        let expected = Data("CompositeAlgorithmSignatures2025".utf8)
            + Data("COMPSIG-MLDSA87-ECDSA-P384-SHA512".utf8)
            + Data([0x00])
            + expectedHash

        let actual = SecureEnclave.MLDSA87P384PrivateKey.messageRepresentative(for: input)
        #expect(actual.count == 130)
        #expect(actual == expected)
    }

    @available(macOS 26.0, *)
    @Test func representationCodableRoundTrip() throws {
        let original = SecureEnclave.MLDSA87P384PrivateKey.Representation(
            mldsa: Data([0x01, 0x02, 0x03]),
            ecdsa: Data([0x04, 0x05, 0x06])
        )
        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(SecureEnclave.MLDSA87P384PrivateKey.Representation.self, from: encoded)
        #expect(decoded.mldsa == original.mldsa)
        #expect(decoded.ecdsa == original.ecdsa)
    }

    @available(macOS 26.0, *)
    @Test func signingConstructionVerifiesSpecTestVector() throws {
        let publicKey = MLDSA87P384TestVector.publicKey
        let signature = MLDSA87P384TestVector.signature
        let mldsa = try MLDSA87.PublicKey(rawRepresentation: publicKey.prefix(2592))
        let ecdsa = try P384.Signing.PublicKey(x963Representation: publicKey.dropFirst(2592))
        let mldsaSignature = signature.prefix(4627)
        let ecdsaSignature = try P384.Signing.ECDSASignature(derRepresentation: signature.dropFirst(4627))

        let message = SecureEnclave.MLDSA87P384PrivateKey.messageRepresentative(for: MLDSA87P384TestVector.message)
        let label = SecureEnclave.MLDSA87P384PrivateKey.Constants.label
        #expect(mldsa.isValidSignature(mldsaSignature, for: message, context: label))
        #expect(!mldsa.isValidSignature(mldsaSignature, for: message))
        #expect(ecdsa.isValidSignature(ecdsaSignature, for: message))

        let otherMessage = SecureEnclave.MLDSA87P384PrivateKey.messageRepresentative(for: Data("tampered".utf8))
        #expect(!mldsa.isValidSignature(mldsaSignature, for: otherMessage, context: label))
        #expect(!ecdsa.isValidSignature(ecdsaSignature, for: otherMessage))
    }

}
