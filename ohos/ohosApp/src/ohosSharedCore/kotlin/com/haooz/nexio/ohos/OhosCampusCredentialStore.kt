@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.haooz.nexio.ohos

import com.haooz.chedule.data.platform.CampusCredentialStore
import com.haooz.chedule.data.platform.CampusCredentials
import kotlinx.cinterop.ByteVar
import kotlinx.cinterop.CPointer
import kotlinx.cinterop.UByteVar
import kotlinx.cinterop.addressOf
import kotlinx.cinterop.alloc
import kotlinx.cinterop.allocArray
import kotlinx.cinterop.get
import kotlinx.cinterop.memScoped
import kotlinx.cinterop.pointed
import kotlinx.cinterop.ptr
import kotlinx.cinterop.readBytes
import kotlinx.cinterop.reinterpret
import kotlinx.cinterop.usePinned
import platform.AssetStoreKit.AssetApi.OH_Asset_Add
import platform.AssetStoreKit.AssetApi.OH_Asset_FreeResultSet
import platform.AssetStoreKit.AssetApi.OH_Asset_ParseAttr
import platform.AssetStoreKit.AssetApi.OH_Asset_Query
import platform.AssetStoreKit.AssetApi.OH_Asset_Remove
import platform.AssetStoreKit.AssetType.ASSET_ACCESSIBILITY_DEVICE_FIRST_UNLOCKED
import platform.AssetStoreKit.AssetType.ASSET_CONFLICT_OVERWRITE
import platform.AssetStoreKit.AssetType.ASSET_NOT_FOUND
import platform.AssetStoreKit.AssetType.ASSET_RETURN_ALL
import platform.AssetStoreKit.AssetType.ASSET_SUCCESS
import platform.AssetStoreKit.AssetType.ASSET_TAG_ACCESSIBILITY
import platform.AssetStoreKit.AssetType.ASSET_TAG_ALIAS
import platform.AssetStoreKit.AssetType.ASSET_TAG_CONFLICT_RESOLUTION
import platform.AssetStoreKit.AssetType.ASSET_TAG_RETURN_TYPE
import platform.AssetStoreKit.AssetType.ASSET_TAG_SECRET
import platform.AssetStoreKit.AssetType.Asset_Attr
import platform.AssetStoreKit.AssetType.Asset_ResultSet

/** Uses the app's private Asset Store Kit namespace, like Keychain and Android Keystore. */
internal object OhosCampusCredentialStore : CampusCredentialStore {
    private val alias = "xzit-campus-account".encodeToByteArray()

    override fun load(): CampusCredentials? = alias.usePinned { name ->
        memScoped {
            val query = allocArray<Asset_Attr>(2)
            query[0].setBytes(ASSET_TAG_ALIAS, name.addressOf(0).reinterpret(), alias.size)
            query[1].setNumber(ASSET_TAG_RETURN_TYPE, ASSET_RETURN_ALL)
            val result = alloc<Asset_ResultSet>()
            if (OH_Asset_Query(query, 2u, result.ptr).toUInt() != ASSET_SUCCESS) return@memScoped null
            try {
                val blob = OH_Asset_ParseAttr(result.results ?: return@memScoped null, ASSET_TAG_SECRET)
                    ?.pointed?.value?.blob ?: return@memScoped null
                val bytes = blob.data?.reinterpret<ByteVar>()?.readBytes(blob.size.toInt())
                    ?: return@memScoped null
                val plaintext = try { bytes.decodeToString() } finally { bytes.fill(0) }
                val studentId = plaintext.substringBefore('\n')
                val password = plaintext.substringAfter('\n', "")
                if (studentId.isNotBlank() && password.isNotEmpty()) CampusCredentials(studentId, password) else null
            } finally {
                OH_Asset_FreeResultSet(result.ptr)
            }
        }
    }

    override fun save(credentials: CampusCredentials?) {
        alias.usePinned { name ->
            memScoped {
                val attributes = allocArray<Asset_Attr>(if (credentials == null) 1 else 4)
                attributes[0].setBytes(ASSET_TAG_ALIAS, name.addressOf(0).reinterpret(), alias.size)
                if (credentials == null) {
                    val status = OH_Asset_Remove(attributes, 1u).toUInt()
                    check(status == ASSET_SUCCESS || status == ASSET_NOT_FOUND) { "Campus credential removal failed ($status)" }
                    return@memScoped
                }
                val bytes = (credentials.studentId + "\n" + credentials.password).encodeToByteArray()
                try {
                    val status = bytes.usePinned { secret ->
                        attributes[1].setBytes(ASSET_TAG_SECRET, secret.addressOf(0).reinterpret(), bytes.size)
                        attributes[2].setNumber(ASSET_TAG_ACCESSIBILITY, ASSET_ACCESSIBILITY_DEVICE_FIRST_UNLOCKED)
                        attributes[3].setNumber(ASSET_TAG_CONFLICT_RESOLUTION, ASSET_CONFLICT_OVERWRITE)
                        OH_Asset_Add(attributes, 4u).toUInt()
                    }
                    check(status == ASSET_SUCCESS) { "Campus credential save failed ($status)" }
                } finally {
                    bytes.fill(0)
                }
            }
        }
    }

    private fun Asset_Attr.setBytes(tag: UInt, data: CPointer<UByteVar>, length: Int) {
        this.tag = tag
        value.blob.data = data
        value.blob.size = length.toUInt()
    }

    private fun Asset_Attr.setNumber(tag: UInt, number: UInt) {
        this.tag = tag
        value.u32 = number
    }
}
