package com.haooz.chedule.data

import com.haooz.chedule.data.platform.AppInfo
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.data.platform.CampusCredentialStore
import com.haooz.chedule.data.platform.CampusCredentials
import com.haooz.chedule.data.platform.ControlDeviceIdentity
import com.haooz.chedule.data.platform.ControlStudentProfile
import com.haooz.chedule.data.platform.HttpResult
import com.haooz.chedule.data.platform.HttpService
import com.haooz.chedule.data.platform.PrivacyConsent
import com.haooz.chedule.data.platform.XzitControlReporting
import com.haooz.chedule.data.storage.AppStorage
import com.haooz.chedule.data.storage.InMemoryKeyValueStore
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

class XzitControlReportingTest {
    @Test
    fun reportsOnlyAfterConsentUsingTheControlProtocol() = runTest {
        val stores = mutableMapOf<String, InMemoryKeyValueStore>()
        AppStorage.init { stores.getOrPut(it) { InMemoryKeyValueStore() } }
        PrivacyConsent.refresh()
        AppInfo.init("3.0.0")
        val account = CampusCredentials("2026000001", "mock-campus-password")
        CampusAccount.install(object : CampusCredentialStore {
            override fun load() = account
            override fun save(credentials: CampusCredentials?) = Unit
        })
        val identity = TestIdentity()
        val server = TestControl()
        val client = XzitControlReporting.Client(identity, server) {
            ControlStudentProfile("Student", "College", "Class", "Major")
        }
        try {
            client.report(account, "foreground")
            assertTrue(server.calls.isEmpty())
            PrivacyConsent.setConsented()
            client.report(account, "foreground")
            client.report(account, "service_open", "campus_card")
            client.report(account, "foreground")
            client.logout(account.studentId)

            assertEquals(listOf(
                "devices/register", "auth/challenges", "auth/assertions", "telemetry/events",
                "telemetry/events", "telemetry/events", "telemetry/events", "telemetry/events", "auth/revoke",
            ), server.calls.map { it.path })
            assertTrue(identity.signatures[0].startsWith("xzitpocket-control-device\n"))
            assertTrue(identity.signatures[1].contains("\nStudent\nCollege\nClass\nMajor\n"))
            assertTrue(server.calls.all { it.headers["X-Student-ID"] == account.studentId })
            assertTrue(server.calls.none { it.body.contains(account.password) })

            val events = server.calls.filter { it.path == "telemetry/events" }.map {
                assertEquals("Bearer access", it.headers["Authorization"])
                Json.parseToJsonElement(it.body).jsonArray.single().jsonObject
            }
            assertEquals(
                listOf("control_login_success", "app_start", "service_open", "foreground", "logout"),
                events.map { it.getValue("type").jsonPrimitive.content },
            )
            val opened = events[2].getValue("properties").jsonObject
            assertEquals("campus_card", opened.getValue("screen").jsonPrimitive.content)
            assertEquals("3.0.0", opened.getValue("app_version").jsonPrimitive.content)
            assertFalse(identity.state.contains("refresh_token"))
        } finally {
            PrivacyConsent.revoke()
            AppInfo.init("unknown")
        }
    }

    private class TestIdentity : ControlDeviceIdentity {
        override val platform = "android"
        var state = ""
        val signatures = mutableListOf<String>()
        private var counter = 0
        override fun publicKey() = "fixture-key"
        override fun sign(message: String) = "signature".also { signatures += message }
        override fun sha256(message: String) = "hashed-student"
        override fun randomToken() = "token-" + counter++
        override fun loadState() = state.takeIf { it.isNotBlank() }
        override fun saveState(value: String) { state = value }
    }

    private data class Call(val path: String, val body: String, val headers: Map<String, String>)

    private class TestControl : HttpService {
        val calls = mutableListOf<Call>()

        override suspend fun post(url: String, body: String, contentType: String, headers: Map<String, String>): HttpResult {
            val path = url.substringAfter("/api/v1/")
            calls += Call(path, body, headers)
            val result = when (path) {
                "devices/register" -> """{"device_serial":"serial","device_token":"device-token"}"""
                "auth/challenges" -> """{"challenge_id":"challenge-id","challenge":"challenge"}"""
                "auth/assertions" -> """{"access_token":"access","refresh_token":"refresh","expires_at":"2099-01-01T00:00:00Z"}"""
                "telemetry/events", "auth/revoke" -> "{}"
                else -> error("Unexpected Control request")
            }
            return HttpResult(200, result.encodeToByteArray())
        }

        override suspend fun get(url: String, headers: Map<String, String>, maxBytes: Long): HttpResult =
            error("Unexpected GET")

        override suspend fun request(
            method: String, url: String, body: String?, contentType: String?, headers: Map<String, String>,
        ): HttpResult = error("Unexpected request")
    }
}
