import Foundation

/// The id-MLDSA87-ECDSA-P384-SHA512 test vector from draft-ietf-lamps-pq-composite-sigs-19 Appendix E.
enum MLDSA87P384TestVector {

    static let message = Data("The quick brown fox jumps over the lazy dog.".utf8)

    /// The raw ML-DSA-87 public key followed by the uncompressed P-384 point.
    static let publicKey = Data(base64Encoded: """
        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
        eT/T8U5Arcap6w==
        """, options: .ignoreUnknownCharacters)!

    /// The ML-DSA-87 signature followed by the DER encoded ECDSA signature.
    static let signature = Data(base64Encoded: """
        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
        """, options: .ignoreUnknownCharacters)!

}
