package dev.steenbakker.mobile_scanner.objects

import com.huawei.hms.ml.scan.HmsScan

/// Barcode formats as raw values shared with the Dart side, mapped to Huawei Scan Kit types.
enum class BarcodeFormats(val intValue: Int, val hmsScanType: Int?) {
    UNKNOWN(-1, null),
    ALL_FORMATS(0, HmsScan.ALL_SCAN_TYPE),
    CODE_128(1, HmsScan.CODE128_SCAN_TYPE),
    CODE_39(2, HmsScan.CODE39_SCAN_TYPE),
    CODE_93(4, HmsScan.CODE93_SCAN_TYPE),
    CODABAR(8, HmsScan.CODABAR_SCAN_TYPE),
    DATA_MATRIX(16, HmsScan.DATAMATRIX_SCAN_TYPE),
    EAN_13(32, HmsScan.EAN13_SCAN_TYPE),
    EAN_8(64, HmsScan.EAN8_SCAN_TYPE),
    ITF(128, HmsScan.ITF14_SCAN_TYPE),
    QR_CODE(256, HmsScan.QRCODE_SCAN_TYPE),
    UPC_A(512, HmsScan.UPCCODE_A_SCAN_TYPE),
    UPC_E(1024, HmsScan.UPCCODE_E_SCAN_TYPE),
    PDF417(2048, HmsScan.PDF417_SCAN_TYPE),
    AZTEC(4096, HmsScan.AZTEC_SCAN_TYPE);

    companion object {
        fun fromRawValue(rawValue: Int): BarcodeFormats {
            return when(rawValue) {
                126, 127 -> ITF
                else -> entries.firstOrNull { it.intValue == rawValue } ?: UNKNOWN
            }
        }

        fun fromHmsScanType(scanType: Int): BarcodeFormats {
            return entries.firstOrNull { it != ALL_FORMATS && it.hmsScanType == scanType } ?: UNKNOWN
        }

        /// Scan Kit types for the requested Dart formats; all types when none are given.
        fun hmsScanTypes(formats: List<Int>?): IntArray {
            val types = formats.orEmpty()
                .mapNotNull { fromRawValue(it).hmsScanType }
                .distinct()
            return if (types.isEmpty()) intArrayOf(HmsScan.ALL_SCAN_TYPE) else types.toIntArray()
        }
    }
}
