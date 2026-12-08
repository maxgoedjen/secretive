import Foundation
import CryptoKit
import LocalAuthentication
import SecretKit

extension CryptoKit.SecureEnclave {

    public enum Backport {

        // P384 keys appear to  be supported in the Secure Enclave, but aren't properly expressed
        // as CryptoKit keys. This is an implementation that (hopefully) behaves the same way as
        // CryptoKit's implementation, in a way that should just enable this to be deleted and
        // function identically if Apple exposes it.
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
                        self.dataRepresentation = unsafe createdAttributes[Constants.tokenObjectID] as! Data
                    }

                    public init(dataRepresentation: Data, authenticationContext: LAContext? = nil) throws {
                        var mutableAttributes: [CFString: Any] = [
                            kSecClass: kSecClassKey,
                            kSecAttrKeyClass: kSecAttrKeyClassPrivate,
                            kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom,
                            kSecAttrKeySizeInBits: 384,
                            kSecAttrApplicationTag: SecureEnclave.Store.Constants.keyTag,
                            kSecReturnRef: true,
                            kSecMatchLimit: kSecMatchLimitAll,
                            kSecReturnAttributes: true
                            ]
                        if let authenticationContext {
                            mutableAttributes[kSecUseAuthenticationContext] = authenticationContext
                        }
                        let queryAttributes = KeychainDictionary(mutableAttributes)
                        var untyped: CFTypeRef?
                        unsafe SecItemCopyMatching(queryAttributes, &untyped)
                        guard let typed = untyped as? [[CFString: Any]],
                              let matching = typed.map({ $0[kSecValueRef] as! SecKey })
                            .first(where: {
                                let attributes = SecKeyCopyAttributes($0) as! [CFString: Any]
                                // A little gross, but should be fine unless people have like, a thousand keys.
                                return unsafe attributes[Constants.tokenObjectID] as? Data == dataRepresentation
                              }),
                              let publicKeySecRef = SecKeyCopyPublicKey(matching)
                        else { throw CouldNotLoadKeyError() }
                        key = matching
                        let publicKeyAttributes = SecKeyCopyAttributes(publicKeySecRef) as! [CFString: Any]
                        let publicKey = publicKeyAttributes[kSecValueData] as! Data
                        self.publicKey = try .init(x963Representation: publicKey)
                        self.dataRepresentation = dataRepresentation
                    }

                    public func signature(for data: Data) throws -> CryptoKit.P384.Signing.ECDSASignature {
                        var signError: SecurityError?
                        guard let signature = unsafe SecKeyCreateSignature(key, .ecdsaSignatureMessageX962SHA384, data as CFData, &signError) else {
                            throw unsafe SigningError(error: signError)
                        }
                        return try .init(derRepresentation: signature as Data)
                    }

                    static func delete(_ key: SecKey) -> OSStatus {
                        SecItemDelete(KeychainDictionary([
                            kSecClass: kSecClassKey,
                            kSecUseDataProtectionKeychain: true,
                            kSecValueRef: key,
                        ]))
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
