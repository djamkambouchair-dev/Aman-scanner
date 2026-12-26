package com.mabrouk.aman_scanner

import android.app.KeyguardManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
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
                    "watch" -> {
                        val on = call.arguments as Boolean
                        if (on && Build.VERSION.SDK_INT >= 33)
                            requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"), 1)
                        WatchJob.set(this, on)
                        result.success(null)
                    }
                    "trust" -> {
                        val set = trusted().toMutableSet()
                        val pkg = call.arguments as String
                        if (!set.remove(pkg)) set.add(pkg)
                        prefs().edit().putStringSet("trusted", set).apply()
                        result.success(null)
                    }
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

    private fun prefs() = getSharedPreferences("aman", MODE_PRIVATE)

    private fun trusted(): Set<String> =
        prefs().getStringSet("trusted", emptySet()) ?: emptySet()

    private fun flag(name: String) =
        Settings.Global.getInt(contentResolver, name, 0) == 1

    private fun device() = mapOf(
        "lock" to (getSystemService(KEYGUARD_SERVICE) as KeyguardManager).isDeviceSecure,
        "adb" to flag(Settings.Global.ADB_ENABLED),
        "dev" to flag(Settings.Global.DEVELOPMENT_SETTINGS_ENABLED),
        "patch" to Build.VERSION.SECURITY_PATCH,
        "wifi" to wifi(),
        "watch" to WatchJob.watching(this)
    )

    // none: غير متصل، weak: مفتوحة أو WEP، ok: مشفرة، unknown: تعذر التحديد
    @Suppress("DEPRECATION")
    private fun wifi(): String = try {
        val cm = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager
        val caps = cm.getNetworkCapabilities(cm.activeNetwork)
        if (caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) != true) "none"
        else if (Build.VERSION.SDK_INT < 31) "unknown"
        else {
            val wm = applicationContext.getSystemService(WIFI_SERVICE) as WifiManager
            when (wm.connectionInfo.currentSecurityType) {
                WifiInfo.SECURITY_TYPE_OPEN, WifiInfo.SECURITY_TYPE_WEP -> "weak"
                WifiInfo.SECURITY_TYPE_UNKNOWN -> "unknown"
                else -> "ok"
            }
        }
    } catch (e: Exception) { "unknown" }

    @Suppress("DEPRECATION")
    private fun fromFile(pkg: String): Boolean = try {
        val installers = setOf(
            "com.google.android.packageinstaller", "com.android.packageinstaller",
            "com.samsung.android.packageinstaller"
        )
        if (Build.VERSION.SDK_INT >= 30) {
            val info = packageManager.getInstallSourceInfo(pkg)
            val local = Build.VERSION.SDK_INT >= 33 &&
                (info.packageSource == PackageInstaller.PACKAGE_SOURCE_LOCAL_FILE ||
                    info.packageSource == PackageInstaller.PACKAGE_SOURCE_DOWNLOADED_FILE)
            local || info.installingPackageName in installers
        } else packageManager.getInstallerPackageName(pkg) in installers
    } catch (e: Exception) { false }

    private fun apps(): List<Map<String, Any>> {
        val accessibility = Settings.Secure.getString(
            contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: ""
        return packageManager.getInstalledPackages(PackageManager.GET_PERMISSIONS)
            .filter {
                val f = it.applicationInfo?.flags ?: 0
                f and ApplicationInfo.FLAG_SYSTEM == 0 && it.packageName != packageName
            }
            .map { inspect(it, accessibility) }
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

    private fun inspect(p: PackageInfo, accessibility: String): Map<String, Any> {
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
        // أذونات عادية: تُعرض للعلم ولا ترفع درجة الخطر
        if (has("RECORD_AUDIO")) add(0, "مسموح له بالميكروفون")
        if (has("CAMERA")) add(0, "مسموح له بالكاميرا")
        if (has("ACCESS_BACKGROUND_LOCATION")) add(2, "يعرف موقعك في الخلفية")
        if (has("READ_CONTACTS")) add(1, "يقرأ جهات الاتصال")
        // لا ننبه إلا عند وجود دليل على التثبيت من ملف APK
        val maker = packageManager.checkSignatures("android", p.packageName) ==
            PackageManager.SIGNATURE_MATCH
        if (!maker && fromFile(p.packageName)) add(3, "ثُبّت من ملف APK خارج المتجر")

        return mapOf(
            "name" to (p.applicationInfo?.loadLabel(packageManager)?.toString() ?: p.packageName),
            "package" to p.packageName,
            "icon" to icon(p.packageName),
            "perms" to listOfNotNull(
                "camera".takeIf { has("CAMERA") },
                "mic".takeIf { has("RECORD_AUDIO") },
                "location".takeIf { has("ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION") },
                "sms".takeIf { has("READ_SMS", "RECEIVE_SMS") },
                "contacts".takeIf { has("READ_CONTACTS") }
            ),
            "score" to score,
            "trusted" to (p.packageName in trusted()),
            "recent" to (System.currentTimeMillis() - p.firstInstallTime < 30L * 86400000),
            "reasons" to reasons
        )
    }
}
