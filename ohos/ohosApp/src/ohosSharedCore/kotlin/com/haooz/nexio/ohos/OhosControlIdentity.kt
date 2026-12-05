@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class, kotlin.io.encoding.ExperimentalEncodingApi::class)

package com.haooz.nexio.ohos

import com.haooz.chedule.data.platform.ControlDeviceIdentity
import kotlin.io.encoding.Base64
import kotlinx.cinterop.addressOf
import kotlinx.cinterop.reinterpret
import kotlinx.cinterop.usePinned
import nexio.nexio_control_public_key
import nexio.nexio_control_random
import nexio.nexio_control_sha256
import nexio.nexio_control_sign
import platform.posix.chmod
import platform.posix.rename

internal object OhosControlIdentity : ControlDeviceIdentity {
    override val platform = "ohos"
    private val base64 = Base64.UrlSafe.withPadding(Base64.PaddingOption.ABSENT)

    override fun publicKey(): String {
        val key = signingKey()
        try {
            val output = ByteArray(128)
            val length = key.usePinned { secret ->
                output.usePinned { encoded ->
                    nexio_control_public_key(secret.addressOf(0).reinterpret(), encoded.addressOf(0).reinterpret(), output.size.toUInt())
                }
            }.toInt()
            check(length > 0)
            return base64.encode(output, 0, length)
        } finally {
            key.fill(0)
        }
    }

    override fun sign(message: String): String {
        val key = signingKey()
        try {
            val data = message.encodeToByteArray()
            val output = ByteArray(80)
            val length = key.usePinned { secret ->
                data.usePinned { plain ->
                    output.usePinned { encoded ->
                        nexio_control_sign(
                            secret.addressOf(0).reinterpret(), plain.addressOf(0).reinterpret(), data.size.toUInt(),
                            encoded.addressOf(0).reinterpret(), output.size.toUInt(),
                        )
                    }
                }
            }.toInt()
            check(length > 0)
            return base64.encode(output, 0, length)
        } finally {
            key.fill(0)
        }
    }

    override fun sha256(message: String): String {
        val data = message.encodeToByteArray()
        val output = ByteArray(32)
        val ok = data.usePinned { plain ->
            output.usePinned { digest ->
                nexio_control_sha256(plain.addressOf(0).reinterpret(), data.size.toUInt(), digest.addressOf(0).reinterpret())
            }
        }
        check(ok)
        return output.toHexString()
    }

    override fun randomToken() = base64.encode(randomBytes(24))

    override fun loadState(): String? = file("state").takeIf { it.exists() }?.readBytes()?.decodeToString()

    override fun saveState(value: String) = save("state", value.encodeToByteArray())

    private fun signingKey(): ByteArray {
        val existing = file("device-key").readBytes()
        if (existing.size == 32) return existing
        return randomBytes(32).also { save("device-key", it) }
    }

    private fun randomBytes(size: Int): ByteArray = ByteArray(size).also { data ->
        check(data.usePinned { nexio_control_random(it.addressOf(0).reinterpret(), size.toUInt()) })
    }

    private fun file(name: String): OhosAppFile {
        check(OhosEnv.isReady)
        return OhosAppFile(OhosEnv.filesDir + "/xzit-control-" + name)
    }

    private fun save(name: String, bytes: ByteArray) {
        val temporary = file("$name.tmp")
        temporary.writeBytes(bytes)
        check(chmod(temporary.path, 0x180u) == 0)
        check(rename(temporary.path, file(name).path) == 0)
    }
}
