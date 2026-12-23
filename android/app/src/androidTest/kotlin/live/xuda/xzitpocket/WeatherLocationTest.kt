package live.xuda.xzitpocket

import android.location.Location
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WeatherLocationTest {
    @Test
    fun givesOnlyRoundedCoordinatesWithoutReadingDeviceLocation() {
        val now = TimeUnit.HOURS.toNanos(1)
        val sample =
            Location("synthetic").apply {
                latitude = 39.91234
                longitude = -73.98123
                elapsedRealtimeNanos = now
            }
        assertEquals(listOf(39.9, -74.0), WeatherLocation.approximate(sample, now))
        assertNull(WeatherLocation.approximate(sample, now + TimeUnit.MINUTES.toNanos(16)))
        sample.latitude = Double.NaN
        assertNull(WeatherLocation.approximate(sample, now))
    }
}
