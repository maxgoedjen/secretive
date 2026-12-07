import Foundation
import CryptoKit
import LocalAuthentication
import SecretKit
import Synchronization
import CryptoTokenKit

extension CryptoKit.SecureEnclave {

    public enum Backport {

        public enum P384 : Sendable {

            public enum Signing : Sendable {

                public struct PrivateKey {

                    public let publicKey: CryptoKit.P384.Signing.PublicKey
                    public let key: SecKey
                    public let dataRepresentation: Data

                    public init(accessControl: SecAccessControl) throws {
                        let id = UUID().uuidString
                        let attributes = KeychainDictionary([
                            kSecAttrLabel: id,
                            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
                            kSecAttrKeySizeInBits: 384,
                            kSecAttrTokenID: kSecAttrTokenIDSecureEnclave,
                            kSecAttrApplicationTag: SecureEnclave.Store.Constants.keyTag,
                            kSecUseDataProtectionKeychain: true,
                            kSecPrivateKeyAttrs: [
                                kSecAttrIsPermanent: true,
                                kSecAttrAccessControl: accessControl
                            ]
                        ])

                        var createKeyError: SecurityError?
                        let keypair = unsafe SecKeyCreateRandomKey(attributes, &createKeyError)
                        if let error = unsafe createKeyError {
                            throw unsafe error.takeRetainedValue() as Error
                        }
                        guard let keypair = keypair, let publicKeySecRef = SecKeyCopyPublicKey(keypair) else {
                            throw KeychainError(statusCode: nil)
                        }
                        let createdAttributes = SecKeyCopyAttributes(keypair) as! [CFString: Any]
                        let publicKeyAttributes = SecKeyCopyAttributes(publicKeySecRef) as! [CFString: Any]
                        let publicKey = publicKeyAttributes[kSecValueData] as! Data
                        self.publicKey = try .init(x963Representation: publicKey)
                        self.key = keypair
                        self.dataRepresentation = createdAttributes["toid" as CFString] as! Data
                    }

                    public init(dataRepresentation: Data) throws {
                        let queryAttributes = KeychainDictionary([
                            kSecClass: kSecClassKey,
                            kSecAttrKeyClass: kSecAttrKeyClassPrivate,
                            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
                            kSecAttrKeySizeInBits: 384,
                            kSecAttrApplicationTag: SecureEnclave.Store.Constants.keyTag,
                            kSecReturnRef: true,
                            kSecMatchLimit: kSecMatchLimitAll,
                            kSecReturnAttributes: true
                            ])
                        var untyped: CFTypeRef?
                        unsafe SecItemCopyMatching(queryAttributes, &untyped)
                        guard let typed = untyped as? [[CFString: Any]],
                              let matching = typed.first(where: {
                                  let ref = $0[kSecValueRef] as! SecKey
                                  let attributes = SecKeyCopyAttributes(ref) as! [CFString: Any]
                                  return attributes["toid" as CFString] as? Data == dataRepresentation
                              }),
                              let publicKeySecRef = SecKeyCopyPublicKey(matching[kSecValueRef] as! SecKey)
                        else { throw CouldNotLoadKeyError()}
                        key = matching[kSecValueRef] as! SecKey
                        let publicKeyAttributes = SecKeyCopyAttributes(publicKeySecRef) as! [CFString: Any]
                        let publicKey = publicKeyAttributes[kSecValueData] as! Data
                        self.publicKey = try .init(x963Representation: publicKey)
                        self.dataRepresentation = dataRepresentation
                    }

                    public func signature(for data: Data) throws -> CryptoKit.P384.Signing.ECDSASignature {
                        var signError: SecurityError?
                        guard let signature = unsafe SecKeyCreateSignature(key, .ecdsaSignatureMessageX962SHA256, data as CFData, &signError) else {
                            throw unsafe SigningError(error: signError)
                        }
                        return try .init(rawRepresentation: signature as Data)
                    }

                }

            }
        }

    }

}

extension CryptoKit.SecureEnclave.Backport.P384.Signing.PrivateKey {

    enum Constants {
        static nonisolated(unsafe) let tokenObjectID = "toid" as CFString
    }
    public struct CouldNotLoadKeyError: Error {}

}
