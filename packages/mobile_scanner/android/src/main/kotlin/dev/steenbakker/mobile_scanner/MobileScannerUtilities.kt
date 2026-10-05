package dev.steenbakker.mobile_scanner

import android.graphics.ImageFormat
import android.graphics.Point
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.Image
import com.huawei.hms.ml.scan.HmsScan
import dev.steenbakker.mobile_scanner.objects.BarcodeFormats
import java.io.ByteArrayOutputStream

fun Image.toByteArray(): ByteArray {
    val yBuffer = planes[0].buffer // Y
    val vuBuffer = planes[2].buffer // VU

    val ySize = yBuffer.remaining()
    val vuSize = vuBuffer.remaining()

    val nv21 = ByteArray(ySize + vuSize)

    yBuffer.get(nv21, 0, ySize)
    vuBuffer.get(nv21, ySize, vuSize)

    val yuvImage = YuvImage(nv21, ImageFormat.NV21, this.width, this.height, null)
    val out = ByteArrayOutputStream()
    yuvImage.compressToJpeg(Rect(0, 0, yuvImage.width, yuvImage.height), 50, out)
    return out.toByteArray()
}

fun HmsScan.toData(corners: List<Point>): Map<String, Any?> = mapOf(
    "corners" to corners.map { corner -> corner.data },
    "displayValue" to (showResult ?: originalValue),
    "format" to BarcodeFormats.fromHmsScanType(scanType).intValue,
    "rawBytes" to originValueByte,
    "rawValue" to originalValue,
)

private val Point.data: Map<String, Double>
    get() = mapOf("x" to x.toDouble(), "y" to y.toDouble())
