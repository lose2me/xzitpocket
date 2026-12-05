package com.haooz.chedule.data

import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.data.platform.CampusCardResult
import com.haooz.chedule.data.platform.CampusCredentialStore
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.CampusDetail
import com.haooz.chedule.data.platform.CampusField
import com.haooz.chedule.data.platform.CampusRecord
import com.haooz.chedule.data.platform.CampusServiceCache
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.data.storage.InMemoryKeyValueStore
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.datetime.LocalDate

class CampusServiceCacheTest {
    @Test
    fun cacheSurvivesStoreReopeningAndStaysScopedToAccountAndDates() {
        val namespaces = mutableMapOf<String, InMemoryKeyValueStore>()
        fun initializeStorage() = AppStorage.init { name -> namespaces.getOrPut(name) { InMemoryKeyValueStore() } }
        fun installAccount(credentials: CampusCredentials?) = CampusAccount.install(object : CampusCredentialStore {
            override fun load() = credentials
            override fun save(credentials: CampusCredentials?) = Unit
        })

        val first = CampusCredentials("2026000001", "test")
        val second = CampusCredentials("2026000002", "test")
        val start = LocalDate(2026, 11, 1)
        val end = LocalDate(2026, 11, 30)
        val key = CampusServiceCache.card(start to end)
        val data = CampusCardResult(
            CampusRecord("Card", listOf(CampusDetail(CampusField.Balance, "12.50"))),
            emptyList(),
            historyAvailable = true,
        )

        initializeStorage()
        installAccount(first)
        try {
            CampusServiceCache.write(first, key, data)
            initializeStorage()
            val entry = requireNotNull(CampusServiceCache.read(first, key))
            assertEquals(data, entry.data)
            assertTrue(entry.isFresh(entry.savedAt + 1))
            assertFalse(entry.isFresh(entry.savedAt + 301_000))
            assertNull(CampusServiceCache.read(first, CampusServiceCache.card(start to start)))

            installAccount(second)
            assertNull(CampusServiceCache.read(second, key))
            assertNull(CampusServiceCache.read(first, key))
            installAccount(first)
            CampusAccount.signOut()
            installAccount(first)
            assertNull(CampusServiceCache.read(first, key))
        } finally {
            CampusAccount.signOut()
            installAccount(null)
        }
    }
}
