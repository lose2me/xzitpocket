package com.haooz.chedule.data

import com.haooz.chedule.data.platform.CampusFailure
import com.haooz.chedule.data.platform.CampusSession
import com.haooz.chedule.data.platform.HttpResult
import com.haooz.chedule.data.platform.HttpService
import com.haooz.chedule.data.platform.campusBookEntries
import com.haooz.chedule.data.platform.campusLegacyMd5
import com.haooz.chedule.data.platform.encryptCampusPassword
import com.haooz.chedule.data.platform.parseCampusRanges
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.test.assertTrue

class CampusSessionTest {
    @Test
    fun campusLegacyEncodingMatchesKnownAlgorithms() {
        assertEquals("386b56a72afeb0a92ac1f633f4c730166481233afeab8b80", encryptCampusPassword(
            "unit-test", "abcdef0123456789fedcba98765432100123456789abcdef", "10001",
        ))
        assertEquals("d41d8cd98f00b204e9800998ecf8427e", campusLegacyMd5(""))
        assertEquals("900150983cd24fb0d6963f7d28e17f72", campusLegacyMd5("abc"))
        assertEquals(listOf(1, 3, 5, 8), parseCampusRanges("1-6周(单),8周", 20))
        assertTrue(parseCampusRanges("93-400", 30).isEmpty())
    }

    @Test
    fun casCallbackUsesHttpsAndPreservesOnlyApplicableCookies() = runTest {
        val transport = FakeHttp(listOf(
            response(302, "location" to listOf("http://myu.xzit.edu.cn/yikat-detail"),
                "Set-Cookie" to listOf("cas_session=test-only; Secure; Path=/cas")),
            response(200, "Set-Cookie" to listOf("card_session=card-only; Secure; Path=/api")),
            response(200),
        ))
        val session = CampusSession(transport)
        session.get("https://ca.xzit.edu.cn/cas/login")
        session.get("https://myu.xzit.edu.cn/api/yikat/info")
        assertEquals("https://myu.xzit.edu.cn/yikat-detail", transport.calls[1].url)
        assertNull(transport.calls[1].headers["Cookie"])
        assertEquals("card_session=card-only", transport.calls[2].headers["Cookie"])
    }

    @Test
    fun campusSessionRejectsRedirectOutsideTheCampusServices() = runTest {
        val transport = FakeHttp(listOf(response(307, "Location" to listOf("https://unrelated.invalid/"))))
        val session = CampusSession(transport)
        assertFailsWith<CampusFailure> {
            session.form("https://ca.xzit.edu.cn/cas/login", mapOf("password" to "test-only"))
        }
        assertEquals(1, transport.calls.size)
    }

    @Test
    fun sharedCasSessionOnlySendsTheTicketToSecureCasRequests() = runTest {
        val transport = FakeHttp(listOf(
            response(200, "Set-Cookie" to listOf("TGC=fixture; Domain=xzit.edu.cn; Path=/cas")),
            response(200), response(200), response(200),
        ))
        val authenticated = CampusSession(transport)
        authenticated.get("https://ca.xzit.edu.cn/cas/login")
        assertTrue(authenticated.hasCasSession())
        val service = authenticated.forkWithCasSession()
        service.get("https://myu.xzit.edu.cn/cas/callback")
        service.get("http://ca.xzit.edu.cn:81/cas/login")
        service.get("https://ca.xzit.edu.cn/cas/login")
        assertNull(transport.calls[1].headers["Cookie"])
        assertNull(transport.calls[2].headers["Cookie"])
        assertEquals("TGC=fixture", transport.calls[3].headers["Cookie"])
    }

    @Test
    fun textbookInfoUsesBookTitlesAndKeepsContinuationLines() {
        val books = campusBookEntries(
            "基础物理教材/刘一<br>李二/大学出版社/第二版&lt;br&gt;微积分（上）/高教出版社",
            emptyList(),
        )
        assertEquals(listOf("基础物理教材", "微积分（上）"), books.map { it.title })
        assertEquals("刘一 · 李二 · 大学出版社 · 第二版", books.first().details.single().value)
    }

    private fun response(code: Int, vararg headers: Pair<String, List<String>>) =
        HttpResult(code, ByteArray(0), headers = headers.toMap())

    private class FakeHttp(private val responses: List<HttpResult>) : HttpService {
        data class Call(val url: String, val headers: Map<String, String>)
        val calls = mutableListOf<Call>()

        override suspend fun request(method: String, url: String, body: String?, contentType: String?, headers: Map<String, String>): HttpResult {
            val result = responses[calls.size]
            calls.add(Call(url, headers))
            return result
        }

        override suspend fun get(url: String, headers: Map<String, String>, maxBytes: Long) =
            request("GET", url, null, null, headers)

        override suspend fun post(url: String, body: String, contentType: String, headers: Map<String, String>) =
            request("POST", url, body, contentType, headers)
    }
}
