// SPDX-License-Identifier: Apache-2.0

import Crypto
import Foundation
import NIOCore
import _CryptoExtras

/// RFC 8332 uses the same public key format for both RSA-SHA2 signature algorithms.
struct NIOSSHRSAHostKey: NIOSSHPublicKeyProtocol {
    static let publicKeyPrefix = "ssh-rsa"

    let rawRepresentation: Data
    private let key: _RSA.Signing.PublicKey

    func isValidSignature<D: DataProtocol>(_ signature: NIOSSHSignatureProtocol, for data: D) -> Bool {
        guard let signature = signature as? any NIOSSHRSASHA2Signature else {
            return false
        }

        let modulusBytes = (self.key.keySizeInBits + 7) / 8
        guard !signature.rawRepresentation.isEmpty, signature.rawRepresentation.count <= modulusBytes else {
            return false
        }
        // RFC 8332 allows signatures with leading zero octets omitted.
        var padded = Data(repeating: 0, count: modulusBytes - signature.rawRepresentation.count)
        padded.append(signature.rawRepresentation)
        return signature.verify(padded, for: data, using: self.key)
    }

    func write(to buffer: inout ByteBuffer) -> Int {
        buffer.writeBytes(self.rawRepresentation)
    }

    static func read(from buffer: inout ByteBuffer) throws -> Self {
        let original = buffer.readableBytesView
        guard let exponent = buffer.readSSHString(), let modulus = buffer.readSSHString(),
            let e = Self.positiveMPInt(exponent), let n = Self.positiveMPInt(modulus),
            let key = try? _RSA.Signing.PublicKey(n: n, e: e)
        else {
            throw NIOSSHError.invalidSSHMessage(reason: "Invalid RSA host key")
        }

        let bytes = original.prefix(original.count - buffer.readableBytes)
        return Self(rawRepresentation: Data(bytes), key: key)
    }

    private static func positiveMPInt(_ bytes: ByteBuffer) -> [UInt8]? {
        let value = bytes.readableBytesView
        guard let first = value.first, first < 0x80 else {
            return nil
        }
        if first == 0 {
            let magnitude = value.dropFirst()
            guard let mostSignificant = magnitude.first, mostSignificant >= 0x80 else {
                return nil
            }
            return Array(magnitude)
        }
        return Array(value)
    }
}

protocol NIOSSHRSASHA2Signature: NIOSSHSignatureProtocol, Sendable {
    func verify<D: DataProtocol>(_ padded: Data, for data: D, using key: _RSA.Signing.PublicKey) -> Bool
}

struct NIOSSHRSASignature<Hash: HashFunction>: NIOSSHRSASHA2Signature {
    static var signaturePrefix: String { "rsa-sha2-\(Hash.Digest.byteCount * 8)" }

    let rawRepresentation: Data

    func verify<D: DataProtocol>(_ padded: Data, for data: D, using key: _RSA.Signing.PublicKey) -> Bool {
        key.isValidSignature(
            _RSA.Signing.RSASignature(rawRepresentation: padded),
            for: Hash.hash(data: data),
            padding: .insecurePKCS1v1_5
        )
    }

    func write(to buffer: inout ByteBuffer) -> Int {
        buffer.writeSSHString(self.rawRepresentation)
    }

    static func read(from buffer: inout ByteBuffer) throws -> Self {
        guard let bytes = buffer.readSSHString() else {
            throw NIOSSHError.invalidSSHMessage(reason: "Invalid RSA-SHA2 signature")
        }
        return Self(rawRepresentation: Data(bytes.readableBytesView))
    }
}
