package com.haooz.chedule.ui.utils

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalContext
import com.haooz.chedule.data.platform.CampusRepairImage
import com.haooz.chedule.ui.activities.campus.CampusRoute
import com.haooz.chedule.ui.navigation.AppRoute
import com.haooz.chedule.ui.navigation.AppRouter
import com.haooz.chedule.ui.navigation.CampusDestination
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
internal fun AndroidCampusRoute(router: AppRouter, route: AppRoute.Campus) {
    val context = LocalContext.current
    if (route.destination == CampusDestination.RepairDetail) {
        CampusRoute(router, route, savePhoto = { bitmap ->
            withContext(Dispatchers.IO) { saveImageToGallery(context, bitmap.asAndroidBitmap(), "repair", "Nexio") }
        })
        return
    }
    if (route.destination != CampusDestination.RepairNew) {
        CampusRoute(router, route)
        return
    }
    val scope = rememberCoroutineScope()
    val pending = remember { mutableStateOf<((CampusRepairImage?) -> Unit)?>(null) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        val callback = pending.value
        pending.value = null
        if (callback == null) return@rememberLauncherForActivityResult
        if (uri == null) {
            callback(null)
            return@rememberLauncherForActivityResult
        }
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    val resolver = context.contentResolver
                    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
                    var sample = 1
                    while (maxOf(options.outWidth, options.outHeight) / sample > 1600) sample *= 2
                    val decoded = resolver.openInputStream(uri)?.use {
                        BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
                    } ?: return@runCatching null
                    try {
                        val buffer = ByteArrayOutputStream()
                        if (!decoded.compress(Bitmap.CompressFormat.JPEG, 82, buffer)) return@runCatching null
                        CampusRepairImage(buffer.toByteArray(), "jpg", "image/jpeg")
                    } finally {
                        decoded.recycle()
                    }
                }.getOrNull()
            }
            callback(result)
        }
    }
    CampusRoute(router, route, pickImage = { callback ->
        pending.value = callback
        launcher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    })
}
