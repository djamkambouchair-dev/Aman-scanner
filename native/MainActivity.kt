package com.mabrouk.aman_scanner

import android.app.KeyguardManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.Canvas
import java.io.ByteArrayOutputStream
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "aman/scan")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "device" -> result.success(device())
                    "apps" -> Thread {
                        try {
                            val list = apps()
                            runOnUiThread { result.success(list) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("scan", e.message, null) }
                        }
                    }.start()
                    "open" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:" + call.arguments as String)
                            )
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun flag(name: String) =
        Settings.Global.getInt(contentResolver, name, 0) == 1

    private fun device() = mapOf(
        "lock" to (getSystemService(KEYGUARD_SERVICE) as KeyguardManager).isDeviceSecure,
        "adb" to flag(Settings.Global.ADB_ENABLED),
        "dev" to flag(Settings.Global.DEVELOPMENT_SETTINGS_ENABLED),
        "patch" to Build.VERSION.SECURITY_PATCH
    )

    @Suppress("DEPRECATION")
    private fun installer(pkg: String): String? = try {
        if (Build.VERSION.SDK_INT >= 30)
            packageManager.getInstallSourceInfo(pkg).installingPackageName
        else packageManager.getInstallerPackageName(pkg)
    } catch (e: Exception) { null }

    private fun apps(): List<Map<String, Any>> {
        val accessibility = Settings.Secure.getString(
            contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: ""
        val stores = setOf(
            "com.android.vending", "com.sec.android.app.samsungapps",
            "com.huawei.appmarket", "com.xiaomi.mipicks", "com.amazon.venezia"
        )
        return packageManager.getInstalledPackages(PackageManager.GET_PERMISSIONS)
            .filter {
                val f = it.applicationInfo?.flags ?: 0
                f and ApplicationInfo.FLAG_SYSTEM == 0 && it.packageName != packageName
            }
            .map { inspect(it, accessibility, stores) }
    }

    private fun icon(pkg: String): ByteArray {
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        val drawable = packageManager.getApplicationIcon(pkg)
        drawable.setBounds(0, 0, 96, 96)
        drawable.draw(Canvas(bitmap))
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        bitmap.recycle()
        return out.toByteArray()
    }

    private fun inspect(p: PackageInfo, accessibility: String, stores: Set<String>): Map<String, Any> {
        val granted = mutableSetOf<String>()
        p.requestedPermissions?.forEachIndexed { i, name ->
            val flags = p.requestedPermissionsFlags?.get(i) ?: 0
            if (flags and PackageInfo.REQUESTED_PERMISSION_GRANTED != 0) granted.add(name)
        }
        var score = 0
        val reasons = mutableListOf<String>()
        fun add(points: Int, text: String) { score += points; reasons.add(text) }
        fun has(vararg names: String) = names.any { "android.permission.$it" in granted }

        if (accessibility.split(':').any { it.startsWith(p.packageName + "/") })
            add(4, "خدمة إمكانية الوصول مفعّلة: يمكنه قراءة الشاشة والتحكم")
        if (has("READ_SMS", "RECEIVE_SMS")) add(3, "يقرأ الرسائل النصية")
        if (p.requestedPermissions?.contains("android.permission.SYSTEM_ALERT_WINDOW") == true)
            add(1, "يطلب الظهور فوق التطبيقات")
        if (has("RECORD_AUDIO")) add(1, "مسموح له بالميكروفون")
        if (has("CAMERA")) add(1, "مسموح له بالكاميرا")
        if (has("ACCESS_BACKGROUND_LOCATION")) add(2, "يعرف موقعك في الخلفية")
        if (has("READ_CONTACTS")) add(1, "يقرأ جهات الاتصال")
        // التطبيقات الموقعة بمفتاح النظام جاءت من صانع الهاتف
        val maker = packageManager.checkSignatures("android", p.packageName) ==
            PackageManager.SIGNATURE_MATCH
        if (!maker && installer(p.packageName) !in stores)
            add(2, "مصدر التثبيت ليس متجراً معروفاً")

        return mapOf(
            "name" to (p.applicationInfo?.loadLabel(packageManager)?.toString() ?: p.packageName),
            "package" to p.packageName,
            "icon" to icon(p.packageName),
            "score" to score,
            "reasons" to reasons
        )
    }
}
