import Foundation
import CryptoKit
import Security

/// 保险库加密服务。
///
/// 设计要点：
/// - 主密钥在首次使用时随机生成，只存 iOS Keychain，
///   访问级别为 `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
///   （设备解锁时可用、不同步到其他设备）；
/// - 用户名与密码用 CryptoKit 的 AES-GCM 加密，数据库里只存密文；
/// - 明文只在用户解锁保险库并主动查看 / 复制时短暂出现在内存中，
///   不写日志、不进搜索索引、不进普通笔记。
enum VaultCrypto {

    enum VaultError: LocalizedError {
        case keychainFailure(OSStatus)
        case encryptionFailure
        case decryptionFailure

        var errorDescription: String? {
            switch self {
            case .keychainFailure(let status):
                return "无法访问系统钥匙串（状态码 \(status)）"
            case .encryptionFailure:
                return "加密失败，请重试"
            case .decryptionFailure:
                return "解密失败，数据可能已损坏"
            }
        }
    }

    private static let keychainService = "com.ri.memoapp.vault"
    private static let keychainAccount = "master-key"

    // MARK: - 加解密

    static func encrypt(_ plaintext: String) throws -> Data {
        let key = try loadOrCreateMasterKey()
        let data = Data(plaintext.utf8)
        do {
            let sealed = try AES.GCM.seal(data, using: key)
            guard let combined = sealed.combined else {
                throw VaultError.encryptionFailure
            }
            return combined
        } catch let error as VaultError {
            throw error
        } catch {
            throw VaultError.encryptionFailure
        }
    }

    static func decrypt(_ ciphertext: Data) throws -> String {
        let key = try loadOrCreateMasterKey()
        do {
            let sealedBox = try AES.GCM.SealedBox(combined: ciphertext)
            let data = try AES.GCM.open(sealedBox, using: key)
            guard let plaintext = String(data: data, encoding: .utf8) else {
                throw VaultError.decryptionFailure
            }
            return plaintext
        } catch let error as VaultError {
            throw error
        } catch {
            throw VaultError.decryptionFailure
        }
    }

    // MARK: - 主密钥（Keychain）

    private static func loadOrCreateMasterKey() throws -> SymmetricKey {
        if let existing = try loadMasterKeyData() {
            return SymmetricKey(data: existing)
        }
        let newKey = SymmetricKey(size: .bits256)
        let keyData = newKey.withUnsafeBytes { Data($0) }
        try saveMasterKeyData(keyData)
        return newKey
    }

    private static func loadMasterKeyData() throws -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            return item as? Data
        case errSecItemNotFound:
            return nil
        default:
            throw VaultError.keychainFailure(status)
        }
    }

    private static func saveMasterKeyData(_ data: Data) throws {
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw VaultError.keychainFailure(status)
        }
    }
}

/// 强密码生成器：大小写字母 + 数字 + 常用符号，保证每类至少出现一个。
enum PasswordGenerator {
    static func generate(length: Int = 16) -> String {
        let lowercase = Array("abcdefghjkmnpqrstuvwxyz")
        let uppercase = Array("ABCDEFGHJKMNPQRSTUVWXYZ")
        let digits = Array("23456789")
        let symbols = Array("!@#$%^&*()-_=+")
        let all = lowercase + uppercase + digits + symbols

        var generator = SystemRandomNumberGenerator()
        var characters: [Character] = [
            lowercase.randomElement(using: &generator)!,
            uppercase.randomElement(using: &generator)!,
            digits.randomElement(using: &generator)!,
            symbols.randomElement(using: &generator)!
        ]
        while characters.count < max(length, 8) {
            characters.append(all.randomElement(using: &generator)!)
        }
        characters.shuffle(using: &generator)
        return String(characters)
    }
}
