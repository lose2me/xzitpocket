package com.haooz.chedule.data

import com.haooz.chedule.data.holiday.HolidayEntry
import com.haooz.chedule.data.platform.XzitControl
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlinx.datetime.LocalDate

class XzitControlTest {
    @Test
    fun readsReleaseAndRejectsUnrecognizedDownloadHosts() {
        val release = """{"latestVersion":"2.2.0","downloadUrl":"https://xuda.live/releases/app.apk","changelog":"Release notes"}"""
        val parsed = assertNotNull(XzitControl.parseRelease(release))
        assertEquals("2.2.0", parsed.tagName)
        assertEquals("Release notes", parsed.body)
        assertNull(XzitControl.parseRelease(release.replace("xuda.live/", "xuda.live.example/")))
        assertNull(XzitControl.parseRelease(release.replace("https:", "http:")))
    }

    @Test
    fun translatesCancelledAndRescheduledClasses() {
        val json = """{"days":[
            {"date":"2026-10-01","name":"国庆节","adjustment":"/"},
            {"date":"2026-10-02","name":"","adjustment":""},
            {"date":"2026-10-03","name":"调课","adjustment":"20261006"}
        ]}"""
        val calendar = assertNotNull(XzitControl.parseCalendarYear(json, 2026))
        assertEquals(LocalDate(2026, 10, 1), calendar.firstDate)
        assertEquals(LocalDate(2026, 10, 3), calendar.lastDate)
        assertEquals(listOf(HolidayEntry.TYPE_HOLIDAY, HolidayEntry.TYPE_WORKSWAP), calendar.entries.map { it.type })
        assertEquals("2026-10-06", calendar.entries.last().followDate)
        assertNull(XzitControl.parseCalendarYear(json, 2025))
    }

    @Test
    fun schoolRoutineKeepsMiddayLabSlotsInThePublishedSectionOrder() {
        val json = """{"slots":[
            {"index":1,"start":"11:00","end":"11:45"},
            {"index":2,"start":"12:00","end":"12:45","lab":true},
            {"index":3,"start":"14:00","end":"14:45"},
            {"index":4,"start":"17:55","end":"18:40"}
        ]}"""
        val routine = assertNotNull(XzitControl.parseSchoolRoutine(json))
        assertEquals(mapOf(1 to "11:00-11:45"), routine.morning)
        assertEquals(mapOf(1 to "12:00-12:45", 2 to "14:00-14:45"), routine.afternoon)
        assertEquals(mapOf(1 to "17:55-18:40"), routine.evening)
        assertNull(XzitControl.parseSchoolRoutine(json.replace("\"index\":4", "\"index\":5")))
    }
}
