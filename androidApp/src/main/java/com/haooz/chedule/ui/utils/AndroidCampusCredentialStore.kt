package com.haooz.chedule.ui.utils

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import com.haooz.chedule.data.platform.CampusCredentialStore
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.data.storage.getStringOrNull
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

object AndroidCampusCredentialStore : CampusCredentialStore {
    private val value = AndroidEncryptedValue("xzit-campus-account", "campus_credentials", "campus_account_ciphertext")

    override fun load(): CampusCredentials? {
        val plaintext = value.load() ?: return null
        val studentId = plaintext.substringBefore('\n')
        val password = plaintext.substringAfter('\n', "")
        return if (studentId.isNotBlank() && password.isNotEmpty()) CampusCredentials(studentId, password) else null
    }

    override fun save(credentials: CampusCredentials?) {
        value.save(credentials?.let { it.studentId + "\n" + it.password })
    }
}

internal class AndroidEncryptedValue(private val alias: String, private val namespace: String, private val keyName: String) {
    private val store get() = AppStorage.store(namespace)

    fun load(): String? {
        val saved = store.getStringOrNull(keyName) ?: return null
        val parts = saved.split('.', limit = 2)
        if (parts.size != 2) return null
        val key = keyStore().getKey(alias, null) as? SecretKey ?: return null
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)))
        }
        return cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP)).decodeToString()
    }

    fun save(value: String?) {
        if (value == null) {
            store.remove(keyName)
            keyStore().deleteEntry(alias)
            return
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, loadOrCreateKey())
        }
        val encoded = value.encodeToByteArray()
        val ciphertext = try { cipher.doFinal(encoded) } finally { encoded.fill(0) }
        store.edit {
            putString(keyName, Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + "." +
                Base64.encodeToString(ciphertext, Base64.NO_WRAP))
        }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").also { it.load(null) }

    private fun loadOrCreateKey(): SecretKey = (keyStore().getKey(alias, null) as? SecretKey)
        ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build())
        }.generateKey()
}
