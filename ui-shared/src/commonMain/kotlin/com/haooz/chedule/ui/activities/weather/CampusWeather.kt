package com.haooz.chedule.ui.activities.weather

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import com.haooz.chedule.data.platform.CampusAccount
import com.haooz.chedule.ui.utils.rememberWeatherVisible
import com.haooz.chedule.weather.WeatherStore
import kotlinx.coroutines.delay

@Composable
fun CampusWeatherRefresh(foreground: Boolean = true) {
    val account by CampusAccount.credentials.collectAsState()
    val signedIn = account != null
    val visible = rememberWeatherVisible()
    LaunchedEffect(foreground, signedIn, visible) {
        if (!foreground || !signedIn || !visible) return@LaunchedEffect
        while (true) {
            WeatherStore.ensureLoaded()
            delay(WeatherStore.nextCheckDelayMs())
        }
    }
}
