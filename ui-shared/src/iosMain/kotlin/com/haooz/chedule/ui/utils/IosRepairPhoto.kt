package com.haooz.chedule.ui.utils

import androidx.compose.ui.graphics.ImageBitmap
import com.haooz.chedule.data.platform.toNSData
import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import platform.Photos.PHAssetChangeRequest
import platform.Photos.PHPhotoLibrary
import platform.UIKit.UIImage
import kotlin.coroutines.resume

@OptIn(ExperimentalForeignApi::class)
internal suspend fun saveIosRepairPhoto(bitmap: ImageBitmap): Boolean {
    val data = withContext(Dispatchers.Default) { encodeImageBitmapPng(bitmap)?.toNSData() } ?: return false
    val image = UIImage.imageWithData(data) ?: return false
    return suspendCancellableCoroutine { continuation ->
        PHPhotoLibrary.sharedPhotoLibrary().performChanges(
            { PHAssetChangeRequest.creationRequestForAssetFromImage(image) },
            { success, _ -> continuation.resume(success) },
        )
    }
}
