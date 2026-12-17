import Foundation
import Security

enum RSAError: LocalizedError {
    case invalidPublicKey
    case keyCreationFailed(String)
    case encryptionFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidPublicKey:
            return "服务器公钥格式无效"
        case .keyCreationFailed(let detail):
            return detail.isEmpty ? "无法解析服务器公钥" : "无法解析服务器公钥：\(detail)"
        case .encryptionFailed(let detail):
            return detail.isEmpty ? "密码加密失败" : "密码加密失败：\(detail)"
        }
    }
}

/// 使用服务器下发的 RSA 公钥（PEM，X.509 SubjectPublicKeyInfo）做 PKCS#1 v1.5 加密
/// 与后端 src/pkg/util/rsa_util.go 的 DecryptPKCS1v15 对应
enum RSAEncryptor {
    static func encrypt(_ plainText: String, publicKeyPEM: String) throws -> String {
        let pkcs1DER = try pkcs1KeyData(fromPEM: publicKeyPEM)
        let attributes: [CFString: Any] = [
            kSecAttrKeyType: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass: kSecAttrKeyClassPublic
        ]
        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(pkcs1DER as CFData, attributes as CFDictionary, &error) else {
            throw RSAError.keyCreationFailed(errorText(error))
        }
        guard let cipherData = SecKeyCreateEncryptedData(key, .rsaEncryptionPKCS1, Data(plainText.utf8) as CFData, &error) else {
            throw RSAError.encryptionFailed(errorText(error))
        }
        return (cipherData as Data).base64EncodedString()
    }

    // MARK: - Private

    /// 去掉 PEM 头尾并 Base64 解码
    private static func pemBody(_ pem: String) throws -> Data {
        let body = pem
            .split(whereSeparator: \.isNewline)
            .filter { !$0.hasPrefix("-----") }
            .joined()
        guard let data = Data(base64Encoded: body) else {
            throw RSAError.invalidPublicKey
        }
        return data
    }

    /// 将 X.509 SubjectPublicKeyInfo 解包为 PKCS#1 RSAPublicKey（SecKeyCreateWithData 需要 PKCS#1）
    private static func pkcs1KeyData(fromPEM pem: String) throws -> Data {
        let der = try pemBody(pem)
        var reader = DERReader(bytes: [UInt8](der))
        guard let outer = try reader.readTLV(), outer.tag == 0x30 else {
            throw RSAError.invalidPublicKey
        }
        var inner = DERReader(bytes: outer.value)
        guard let first = try inner.readTLV() else {
            throw RSAError.invalidPublicKey
        }
        if first.tag == 0x02 {
            // 已经是 PKCS#1 结构（SEQUENCE { INTEGER modulus, INTEGER exponent }）
            return der
        }
        guard first.tag == 0x30 else {
            throw RSAError.invalidPublicKey
        }
        // 跳过 AlgorithmIdentifier，读取 BIT STRING（内容即 PKCS#1 公钥）
        guard let bitString = try inner.readTLV(), bitString.tag == 0x03, bitString.value.count > 1 else {
            throw RSAError.invalidPublicKey
        }
        return Data(bitString.value.dropFirst())
    }

    private static func errorText(_ error: Unmanaged<CFError>?) -> String {
        guard let error else { return "" }
        let cfError = error.takeRetainedValue() as Error
        return cfError.localizedDescription
    }
}

/// 极简 DER TLV 读取器（只处理单字节 tag 与常规长度编码）
private struct DERReader {
    let bytes: [UInt8]
    var index = 0

    mutating func readTLV() throws -> (tag: UInt8, value: [UInt8])? {
        guard index < bytes.count else { return nil }
        let tag = bytes[index]
        index += 1
        guard index < bytes.count else { throw RSAError.invalidPublicKey }
        var length = Int(bytes[index])
        index += 1
        if length & 0x80 != 0 {
            let lengthBytes = length & 0x7F
            guard lengthBytes > 0, lengthBytes <= 4, index + lengthBytes <= bytes.count else {
                throw RSAError.invalidPublicKey
            }
            length = 0
            for _ in 0..<lengthBytes {
                length = (length << 8) | Int(bytes[index])
                index += 1
            }
        }
        guard length >= 0, index + length <= bytes.count else {
            throw RSAError.invalidPublicKey
        }
        let value = Array(bytes[index..<(index + length)])
        index += length
        return (tag, value)
    }
}
