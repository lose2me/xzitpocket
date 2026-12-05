@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.haooz.chedule.data

import com.haooz.chedule.data.platform.CampusCredentialStore
import com.haooz.chedule.data.platform.CampusCredentials
import kotlinx.cinterop.ByteVar
import kotlinx.cinterop.addressOf
import kotlinx.cinterop.alloc
import kotlinx.cinterop.memScoped
import kotlinx.cinterop.ptr
import kotlinx.cinterop.readBytes
import kotlinx.cinterop.reinterpret
import kotlinx.cinterop.usePinned
import kotlinx.cinterop.value
import platform.CoreFoundation.CFDataCreate
import platform.CoreFoundation.CFDataGetBytePtr
import platform.CoreFoundation.CFDataGetLength
import platform.CoreFoundation.CFDataRef
import platform.CoreFoundation.CFDictionaryAddValue
import platform.CoreFoundation.CFDictionaryCreateMutable
import platform.CoreFoundation.CFMutableDictionaryRef
import platform.CoreFoundation.CFRelease
import platform.CoreFoundation.CFStringCreateWithCString
import platform.CoreFoundation.CFTypeRefVar
import platform.CoreFoundation.kCFAllocatorDefault
import platform.CoreFoundation.kCFBooleanTrue
import platform.CoreFoundation.kCFStringEncodingUTF8
import platform.Security.SecItemAdd
import platform.Security.SecItemCopyMatching
import platform.Security.SecItemDelete
import platform.Security.SecItemUpdate
import platform.Security.errSecItemNotFound
import platform.Security.errSecSuccess
import platform.Security.kSecAttrAccessible
import platform.Security.kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
import platform.Security.kSecAttrAccount
import platform.Security.kSecAttrService
import platform.Security.kSecClass
import platform.Security.kSecClassGenericPassword
import platform.Security.kSecMatchLimit
import platform.Security.kSecMatchLimitOne
import platform.Security.kSecReturnData
import platform.Security.kSecValueData

object IosCampusCredentialStore : CampusCredentialStore {
    override fun load(): CampusCredentials? = withQuery { query ->
        CFDictionaryAddValue(query, kSecReturnData, kCFBooleanTrue)
        CFDictionaryAddValue(query, kSecMatchLimit, kSecMatchLimitOne)
        memScoped {
            val result = alloc<CFTypeRefVar>()
            if (SecItemCopyMatching(query, result.ptr) != errSecSuccess) return@memScoped null
            val value = result.value as? CFDataRef ?: return@memScoped null
            try {
                val bytes = CFDataGetBytePtr(value)?.reinterpret<ByteVar>()?.readBytes(CFDataGetLength(value).toInt())
                    ?: return@memScoped null
                val text = try { bytes.decodeToString() } finally { bytes.fill(0) }
                val id = text.substringBefore('\n')
                val password = text.substringAfter('\n', "")
                if (id.isNotBlank() && password.isNotEmpty()) CampusCredentials(id, password) else null
            } finally {
                CFRelease(value)
            }
        }
    }

    override fun save(credentials: CampusCredentials?) {
        withQuery { query ->
            if (credentials == null) {
                val status = SecItemDelete(query)
                check(status == errSecSuccess || status == errSecItemNotFound)
                return@withQuery
            }
            val bytes = (credentials.studentId + "\n" + credentials.password).encodeToByteArray()
            val data = try {
                bytes.usePinned { CFDataCreate(kCFAllocatorDefault, it.addressOf(0).reinterpret(), bytes.size.toLong()) }
            } finally {
                bytes.fill(0)
            } ?: error("Keychain data could not be allocated")
            try {
                val values = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, null, null)
                    ?: error("Keychain attributes could not be allocated")
                try {
                    CFDictionaryAddValue(values, kSecValueData, data)
                    val status = SecItemUpdate(query, values)
                    if (status == errSecItemNotFound) {
                        CFDictionaryAddValue(query, kSecValueData, data)
                        CFDictionaryAddValue(query, kSecAttrAccessible, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly)
                        check(SecItemAdd(query, null) == errSecSuccess)
                    } else {
                        check(status == errSecSuccess)
                    }
                } finally {
                    CFRelease(values)
                }
            } finally {
                CFRelease(data)
            }
        }
    }

    private inline fun <T> withQuery(block: (CFMutableDictionaryRef) -> T): T {
        val service = CFStringCreateWithCString(kCFAllocatorDefault, "live.xuda.xzitpocket.campus", kCFStringEncodingUTF8)
        val account = CFStringCreateWithCString(kCFAllocatorDefault, "student", kCFStringEncodingUTF8)
        val query = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, null, null)
        try {
            checkNotNull(service)
            checkNotNull(account)
            checkNotNull(query)
            CFDictionaryAddValue(query, kSecClass, kSecClassGenericPassword)
            CFDictionaryAddValue(query, kSecAttrService, service)
            CFDictionaryAddValue(query, kSecAttrAccount, account)
            return block(query)
        } finally {
            query?.let { CFRelease(it) }
            account?.let { CFRelease(it) }
            service?.let { CFRelease(it) }
        }
    }
}
