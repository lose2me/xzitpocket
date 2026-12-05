package com.haooz.chedule.ui.utils

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import com.haooz.chedule.data.platform.ControlDeviceIdentity
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.Signature
import java.security.spec.ECGenParameterSpec

internal object AndroidControlIdentity : ControlDeviceIdentity {
    private const val ALIAS = "xzitpocket-control-device-signing"
    private val random = SecureRandom()
    private val state = AndroidEncryptedValue("xzitpocket-control-state", "xzit_control_reporting", "encrypted_state")

    override val platform = "android"
    override fun publicKey(): String = encode(key().public.encoded)

    override fun sign(message: String): String = encode(Signature.getInstance("SHA256withECDSA").run {
        initSign(key().private)
        update(message.encodeToByteArray())
        sign()
    })

    override fun sha256(message: String): String = MessageDigest.getInstance("SHA-256")
        .digest(message.encodeToByteArray()).toHexString()

    override fun randomToken(): String = encode(ByteArray(24).also(random::nextBytes))

    override fun loadState(): String? = state.load()
    override fun saveState(value: String) = state.save(value)

    private fun key(): KeyPair {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = store.getEntry(ALIAS, null) as? KeyStore.PrivateKeyEntry
        if (existing != null) return KeyPair(existing.certificate.publicKey, existing.privateKey)
        return KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore").run {
            initialize(KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_SIGN)
                .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                .setDigests(KeyProperties.DIGEST_SHA256)
                .build())
            generateKeyPair()
        }
    }

    private fun encode(bytes: ByteArray) = Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)
}
