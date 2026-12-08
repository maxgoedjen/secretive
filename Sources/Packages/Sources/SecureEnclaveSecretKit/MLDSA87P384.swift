import Foundation
import CryptoKit
import LocalAuthentication

extension SecureEnclave {

    /// A composite ML-DSA-87 and ECDSA P-384 key, as specified for ssh-mldsa87-p384.
    /// https://datatracker.ietf.org/doc/html/draft-ietf-sshm-composite-sigs-01
    @available(macOS 26.0, *)
    struct MLDSA87P384PrivateKey {

        let mldsa: CryptoKit.SecureEnclave.MLDSA87.PrivateKey
        let ecdsa: CryptoKit.SecureEnclave.Backport.P384.Signing.PrivateKey

        init(accessControl: SecAccessControl) throws {
            mldsa = try CryptoKit.SecureEnclave.MLDSA87.PrivateKey(accessControl: accessControl)
            ecdsa = try CryptoKit.SecureEnclave.Backport.P384.Signing.PrivateKey(accessControl: accessControl)
        }

        init(dataRepresentation: Data, authenticationContext: LAContext? = nil) throws {
            let representation = try JSONDecoder().decode(Representation.self, from: dataRepresentation)
            mldsa = try CryptoKit.SecureEnclave.MLDSA87.PrivateKey(dataRepresentation: representation.mldsa, authenticationContext: authenticationContext)
            ecdsa = try CryptoKit.SecureEnclave.Backport.P384.Signing.PrivateKey(dataRepresentation: representation.ecdsa, authenticationContext: authenticationContext)
        }

        var dataRepresentation: Data {
            get throws {
                try JSONEncoder().encode(Representation(mldsa: mldsa.dataRepresentation, ecdsa: ecdsa.dataRepresentation))
            }
        }

        /// The raw ML-DSA-87 public key followed by the uncompressed P-384 point.
        var publicKey: Data {
            mldsa.publicKey.rawRepresentation + ecdsa.publicKey.x963Representation
        }

        /// The ML-DSA-87 signature followed by the fixed width P-384 r and s values.
        func signature(for data: Data) throws -> Data {
            let message = Self.messageRepresentative(for: data)
            let mldsaSignature = try mldsa.signature(for: message, context: Constants.label)
            let ecdsaSignature = try ecdsa.signature(for: message)
            return mldsaSignature + ecdsaSignature.rawRepresentation
        }

        /// The message representative M' that both component algorithms sign, using an empty context.
        static func messageRepresentative(for data: Data) -> Data {
            Constants.prefix + Constants.label + Data([0]) + Data(SHA512.hash(data: data))
        }

    }

}

@available(macOS 26.0, *)
extension SecureEnclave.MLDSA87P384PrivateKey {

    /// The opaque Secure Enclave handles of both component keys.
    struct Representation: Codable {
        let mldsa: Data
        let ecdsa: Data
    }

    enum Constants {
        static let prefix = Data("CompositeAlgorithmSignatures2025".utf8)
        static let label = Data("COMPSIG-MLDSA87-ECDSA-P384-SHA512".utf8)
    }

}
