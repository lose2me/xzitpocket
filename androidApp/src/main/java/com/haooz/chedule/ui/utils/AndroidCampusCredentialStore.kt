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
    private const val KEY_ALIAS = "xzit-campus-account"
    private const val STORE_KEY = "campus_account_ciphertext"
    private val store get() = AppStorage.store("campus_credentials")

    override fun load(): CampusCredentials? {
        val value = store.getStringOrNull(STORE_KEY) ?: return null
        val parts = value.split('.', limit = 2)
        if (parts.size != 2) return null
        val key = keyStore().getKey(KEY_ALIAS, null) as? SecretKey ?: return null
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)))
        }
        val plaintext = cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP)).decodeToString()
        val studentId = plaintext.substringBefore('\n')
        val password = plaintext.substringAfter('\n', "")
        return if (studentId.isNotBlank() && password.isNotEmpty()) CampusCredentials(studentId, password) else null
    }

    override fun save(credentials: CampusCredentials?) {
        if (credentials == null) {
            store.remove(STORE_KEY)
            keyStore().deleteEntry(KEY_ALIAS)
            return
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.ENCRYPT_MODE, loadOrCreateKey())
        }
        val encoded = (credentials.studentId + "\n" + credentials.password).encodeToByteArray()
        val ciphertext = try { cipher.doFinal(encoded) } finally { encoded.fill(0) }
        store.edit {
            putString(STORE_KEY, Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + "." +
                Base64.encodeToString(ciphertext, Base64.NO_WRAP))
        }
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance("AndroidKeyStore").also { it.load(null) }

    private fun loadOrCreateKey(): SecretKey = (keyStore().getKey(KEY_ALIAS, null) as? SecretKey)
        ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build())
        }.generateKey()
}
