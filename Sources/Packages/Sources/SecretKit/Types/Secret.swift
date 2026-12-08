import Foundation

/// The base protocol for describing a Secret
public protocol Secret: Identifiable, Hashable, Sendable {

    /// A user-facing string identifying the Secret.
    var name: String { get }
    /// The public key data for the secret.
    var publicKey: Data { get }
    /// The attributes of the key.
    var attributes: Attributes { get }

}

public extension Secret {

    /// The algorithm and key size this secret uses.
    var keyType: KeyType {
        attributes.keyType
    }

    /// Whether the secret requires authentication before use.
    var authenticationRequirement: AuthenticationRequirement {
        attributes.authentication
    }
    /// An attribution string to apply to the generated public key.
    var publicKeyAttribution: String? {
        attributes.publicKeyAttribution
    }

}

/// The type of algorithm the Secret uses.
public struct KeyType: Hashable, Sendable, Codable, CustomStringConvertible {

    public static let ecdsa256 = KeyType(algorithm: .ecdsa, size: 256)
    public static let ecdsa384 = KeyType(algorithm: .ecdsa, size: 384)
    public static let mldsa65 = KeyType(algorithm: .mldsa, size: 65)
    public static let mldsa87 = KeyType(algorithm: .mldsa, size: 87)
    public static let mldsa87ecdsa384 = KeyType(algorithm: .mldsaEcdsa384, size: 87)
    public static let rsa2048 = KeyType(algorithm: .rsa, size: 2048)

    /// Case names are persisted in the attributes of every stored secret, so renaming one makes existing secrets unreadable.
    public enum Algorithm: Hashable, Sendable, Codable {
        case ecdsa
        case mldsa
        /// A composite of ML-DSA and ECDSA P-384, where the size refers to the ML-DSA parameter set.
        case mldsaEcdsa384
        case rsa
    }

    public var algorithm: Algorithm
    public var size: Int

    public init(algorithm: Algorithm, size: Int) {
        self.algorithm = algorithm
        self.size = size
    }

    /// Initializes the Algorithm with a secAttr representation of an algorithm.
    /// - Parameter secAttr: the secAttr, represented as an NSNumber.
    public init?(secAttr: NSNumber, size: Int) {
        let secAttrString = secAttr.stringValue as CFString
        switch secAttrString {
        case kSecAttrKeyTypeEC:
            algorithm = .ecdsa
        case kSecAttrKeyTypeRSA:
            algorithm = .rsa
        default:
            return nil
        }
        self.size = size
    }
    
    public var secAttrKeyType: CFString? {
        switch algorithm {
        case .ecdsa:
            kSecAttrKeyTypeEC
        case .rsa:
            kSecAttrKeyTypeRSA
        case .mldsa, .mldsaEcdsa384:
            nil
        }
    }
    
    public var description: String {
        switch algorithm {
        case .mldsaEcdsa384:
            "mldsa-\(size)+ecdsa-384"
        default:
            "\(algorithm)-\(size)"
        }
    }
}
