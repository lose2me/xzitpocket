package live.xuda.xzitpocket

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ClassFocusTest {
    @Test
    fun manualChoiceOnlySpansTheSelectedClass() {
        val on = FocusOverride().toggle(0, 50, 10)
        assertTrue(on.mute)
        assertTrue(on.effectiveEnd(0, 40) == 50L)
        assertTrue(on.effectiveEnd(60, 40) == 60L)
        val off = on.toggle(0, 50, 20)
        assertFalse(off.mute)
        assertTrue(off.effectiveEnd(60, 49) == 0L)
        assertTrue(off.effectiveEnd(60, 50) == 60L)
        assertFalse(FocusOverride().toggle(40, 50, 10).mute)
    }

    @Test
    fun publishesOnSubscribeAtBoundariesAndAfterAMissedAlarm() {
        assertTrue(focusTransition(-1, 0, 10))
        assertTrue(focusTransition(0, 20, 10))
        assertTrue(focusTransition(20, 0, 20))
        assertTrue(focusTransition(20, 30, 20))
        assertTrue(focusTransition(20, 40, 31))
    }

    @Test
    fun replanningOrOverlappingClassesRespectManualDismissal() {
        assertFalse(focusTransition(0, 0, 10))
        assertFalse(focusTransition(20, 20, 10))
        assertFalse(focusTransition(20, 30, 10))
        assertFalse(focusTransition(30, 20, 10))
    }
}
