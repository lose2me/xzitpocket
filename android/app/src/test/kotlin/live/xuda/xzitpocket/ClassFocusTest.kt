package live.xuda.xzitpocket

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ClassFocusTest {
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
