package live.xuda.xzitpocket

import org.junit.Assert.assertEquals
import org.junit.Test

class AppProfileTest {
    @Test
    fun theBridgeNeverUsesTheRawIdOrTheLegacyEmulatorConstant() {
        assertEquals("", AppProfile.identifier(null))
        assertEquals("", AppProfile.identifier("  "))
        assertEquals("", AppProfile.identifier("9774d56d682e549c"))
        assertEquals(
            "5ed3f64a2fc257e74ca759b4beed1555effca8dce6d84340517ee67fcce97b78",
            AppProfile.identifier("test-profile-id"),
        )
    }
}
