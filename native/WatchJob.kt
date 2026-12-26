package com.mabrouk.aman_scanner

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

class WatchJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
            try { check(this) } finally { jobFinished(params, false) }
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters) = true

    companion object {
        private fun prefs(c: Context) = c.getSharedPreferences("aman", Context.MODE_PRIVATE)

        fun watching(c: Context) = prefs(c).getBoolean("watch", false)

        private fun installed(c: Context) =
            c.packageManager.getInstalledApplications(0).map { it.packageName }.toSet()

        fun set(c: Context, on: Boolean) {
            val scheduler = c.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            val edit = prefs(c).edit().putBoolean("watch", on)
            if (on) {
                // القائمة الحالية هي نقطة البداية، فلا ننبه على القديم
                edit.putStringSet("known", installed(c))
                scheduler.schedule(
                    JobInfo.Builder(7, ComponentName(c, WatchJob::class.java))
                        .setPeriodic(15 * 60 * 1000L)
                        .setPersisted(true)
                        .build()
                )
            } else scheduler.cancel(7)
            edit.apply()
        }

        fun check(c: Context) {
            val known = prefs(c).getStringSet("known", null) ?: return
            val now = installed(c)
            (now - known).forEach { notify(c, it) }
            prefs(c).edit().putStringSet("known", now).apply()
        }

        private fun notify(c: Context, pkg: String) {
            val pm = c.packageManager
            val info = try {
                pm.getPackageInfo(pkg, PackageManager.GET_PERMISSIONS)
            } catch (e: Exception) { return }
            val name = info.applicationInfo?.loadLabel(pm)?.toString() ?: pkg
            val wanted = info.requestedPermissions?.toList() ?: emptyList()
            val sensitive = listOf(
                "READ_SMS" to "الرسائل", "RECORD_AUDIO" to "الميكروفون",
                "CAMERA" to "الكاميرا", "ACCESS_FINE_LOCATION" to "الموقع",
                "READ_CONTACTS" to "جهات الاتصال"
            ).filter { "android.permission." + it.first in wanted }.map { it.second }
            val text = if (sensitive.isEmpty()) "لا يطلب أذونات حساسة من قائمتنا"
                else "قد يطلب: " + sensitive.joinToString("، ")

            val manager = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        "new_apps", "التطبيقات الجديدة", NotificationManager.IMPORTANCE_DEFAULT
                    )
                )
                Notification.Builder(c, "new_apps")
            } else @Suppress("DEPRECATION") Notification.Builder(c)
            val open = PendingIntent.getActivity(
                c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
            )
            manager.notify(
                pkg.hashCode(),
                builder.setSmallIcon(android.R.drawable.ic_dialog_info)
                    .setContentTitle("تطبيق جديد: $name")
                    .setContentText(text)
                    .setContentIntent(open)
                    .setAutoCancel(true)
                    .build()
            )
        }
    }
}
