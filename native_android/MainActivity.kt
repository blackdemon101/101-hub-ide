package com.blackdemon.hub_101_ide

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.system.Os
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedWriter
import java.io.File
import java.io.OutputStreamWriter
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.zip.ZipFile

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.blackdemon.hub101/shell"
    private val executor = Executors.newCachedThreadPool()

    private class ManagedTask(
        val id: String,
        val command: String,
        val mode: String,
        val process: Process,
        val logBuffer: StringBuffer = StringBuffer(),
        @Volatile var exitCode: Int? = null,
        @Volatile var finished: Boolean = false,
        val startedAtMs: Long = System.currentTimeMillis()
    )

    private val tasks = ConcurrentHashMap<String, ManagedTask>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "execCommand" -> {
                    val command = call.argument<String>("command") ?: ""
                    val workingDir = call.argument<String>("workingDir") ?: filesDir.absolutePath
                    val mode = call.argument<String>("mode") ?: "sandbox"
                    val rootfsPath = call.argument<String>("rootfsPath") ?: ""
                    val prootPath = call.argument<String>("prootPath") ?: ""
                    val rishPath = call.argument<String>("rishPath") ?: ""
                    val envMap = call.argument<Map<String, String>>("env") ?: emptyMap()
                    val timeoutSec = call.argument<Int>("timeoutSec") ?: 120

                    executor.execute {
                        val res = runShellCommand(
                            command = command,
                            workingDir = workingDir,
                            mode = mode,
                            rootfsPath = rootfsPath,
                            prootPath = prootPath,
                            rishPath = rishPath,
                            extraEnv = envMap,
                            timeoutSec = timeoutSec
                        )
                        runOnUiThread { result.success(res) }
                    }
                }
                "startTask" -> {
                    val command = call.argument<String>("command") ?: ""
                    val workingDir = call.argument<String>("workingDir") ?: filesDir.absolutePath
                    val mode = call.argument<String>("mode") ?: "sandbox"
                    val rootfsPath = call.argument<String>("rootfsPath") ?: ""
                    val prootPath = call.argument<String>("prootPath") ?: ""
                    val rishPath = call.argument<String>("rishPath") ?: ""
                    val envMap = call.argument<Map<String, String>>("env") ?: emptyMap()

                    executor.execute {
                        val res = startBackgroundTask(
                            command = command,
                            workingDir = workingDir,
                            mode = mode,
                            rootfsPath = rootfsPath,
                            prootPath = prootPath,
                            rishPath = rishPath,
                            extraEnv = envMap
                        )
                        runOnUiThread { result.success(res) }
                    }
                }
                "getTaskStatus" -> {
                    val taskId = call.argument<String>("taskId") ?: ""
                    val task = tasks[taskId]
                    if (task == null) {
                        result.success(mapOf("found" to false))
                    } else {
                        val logText = synchronized(task.logBuffer) {
                            val str = task.logBuffer.toString()
                            if (str.length > 64000) str.substring(str.length - 64000) else str
                        }
                        result.success(
                            mapOf(
                                "found" to true,
                                "id" to task.id,
                                "command" to task.command,
                                "mode" to task.mode,
                                "finished" to task.finished,
                                "exitCode" to (task.exitCode ?: -999),
                                "log" to logText,
                                "startedAtMs" to task.startedAtMs
                            )
                        )
                    }
                }
                "sendTaskInput" -> {
                    val taskId = call.argument<String>("taskId") ?: ""
                    val input = call.argument<String>("input") ?: ""
                    val task = tasks[taskId]
                    if (task == null || task.finished) {
                        result.success(false)
                    } else {
                        executor.execute {
                            val ok = try {
                                val writer = BufferedWriter(OutputStreamWriter(task.process.outputStream))
                                writer.write(input)
                                if (!input.endsWith("\n")) writer.newLine()
                                writer.flush()
                                true
                            } catch (_: Exception) {
                                false
                            }
                            runOnUiThread { result.success(ok) }
                        }
                    }
                }
                "killTask" -> {
                    val taskId = call.argument<String>("taskId") ?: ""
                    val task = tasks[taskId]
                    if (task != null) {
                        try {
                            task.process.destroy()
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                task.process.destroyForcibly()
                            }
                        } catch (_: Exception) {
                        }
                        task.finished = true
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                }
                "listTasks" -> {
                    val list = tasks.values.map { t ->
                        mapOf(
                            "id" to t.id,
                            "command" to t.command,
                            "mode" to t.mode,
                            "finished" to t.finished,
                            "exitCode" to (t.exitCode ?: -999),
                            "startedAtMs" to t.startedAtMs
                        )
                    }
                    result.success(list)
                }
                "getDeviceInfo" -> {
                    executor.execute {
                        val info = collectDeviceInfo()
                        runOnUiThread { result.success(info) }
                    }
                }
                "readSystemStats" -> {
                    executor.execute {
                        val stats = collectSystemStats()
                        runOnUiThread { result.success(stats) }
                    }
                }
                "getInstalledPackages" -> {
                    val includeSystem = call.argument<Boolean>("includeSystem") ?: false
                    executor.execute {
                        val pkgs = listInstalledPackages(includeSystem)
                        runOnUiThread { result.success(pkgs) }
                    }
                }
                "inspectApkNative" -> {
                    val apkPath = call.argument<String>("apkPath") ?: ""
                    executor.execute {
                        val details = inspectApk(apkPath)
                        runOnUiThread { result.success(details) }
                    }
                }
                "setFileExecutable" -> {
                    val path = call.argument<String>("path") ?: ""
                    val ok = makeExecutable(path)
                    result.success(ok)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun detectSuPath(): String? {
        val paths = listOf(
            "/system/bin/su",
            "/system/xbin/su",
            "/sbin/su",
            "/su/bin/su",
            "/debug_ramdisk/su",
            "/data/adb/ksu/bin/su",
            "/data/adb/ap/bin/su",
            "/vendor/bin/su"
        )
        for (p in paths) {
            if (File(p).exists()) return p
        }
        return null
    }

    private fun detectRootManager(): String {
        return when {
            File("/data/adb/magisk").exists() || File("/sbin/.magisk").exists() || File("/debug_ramdisk/.magisk").exists() -> "Magisk"
            File("/data/adb/ksu").exists() -> "KernelSU"
            File("/data/adb/ap").exists() -> "APatch"
            File("/su").exists() -> "SuperSU"
            detectSuPath() != null -> "Generic su"
            else -> "None"
        }
    }

    private fun detectBusyboxPath(): String? {
        val paths = listOf(
            "/system/bin/busybox",
            "/system/xbin/busybox",
            "/sbin/busybox",
            "/data/adb/magisk/busybox",
            "/data/adb/ksu/bin/busybox",
            "/data/data/com.termux/files/usr/bin/busybox",
            File(filesDir, ".101hub/bin/busybox").absolutePath
        )
        return paths.firstOrNull { File(it).exists() }
    }

    private fun isPackageInstalled(pkg: String): Boolean {
        return try {
            packageManager.getPackageInfo(pkg, 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun collectDeviceInfo(): Map<String, Any> {
        val suPath = detectSuPath()
        val hasSu = suPath != null
        val rootMgr = detectRootManager()
        val busybox = detectBusyboxPath()
        val termuxBin = File("/data/data/com.termux/files/usr/bin").exists()
        val shizukuInstalled = isPackageInstalled("moe.shizuku.privileged.api")
        val termuxAppInstalled = isPackageInstalled("com.termux")
        val stats = collectSystemStats()

        var wifiSsid = ""
        var wifiBssid = ""
        var wifiIp = ""
        var wifiLinkSpeed = 0
        var wifiFrequency = 0
        try {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            val wi = wm?.connectionInfo
            if (wi != null) {
                wifiSsid = wi.ssid?.replace("\"", "") ?: ""
                wifiBssid = wi.bssid ?: ""
                wifiLinkSpeed = wi.linkSpeed
                wifiFrequency = wi.frequency
                val ipInt = wi.ipAddress
                if (ipInt != 0) {
                    wifiIp = "${ipInt and 0xff}.${ipInt shr 8 and 0xff}.${ipInt shr 16 and 0xff}.${ipInt shr 24 and 0xff}"
                }
            }
        } catch (_: Exception) {
        }

        val selinux = try {
            val f = File("/sys/fs/selinux/enforce")
            if (f.canRead()) {
                if (f.readText().trim() == "1") "Enforcing" else "Permissive"
            } else {
                "Unknown (Restricted)"
            }
        } catch (_: Exception) {
            "Unknown"
        }

        val extDir = try {
            Environment.getExternalStorageDirectory()?.absolutePath ?: "/sdcard"
        } catch (_: Exception) {
            "/sdcard"
        }

        return mapOf(
            "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: "unknown"),
            "supportedAbis" to Build.SUPPORTED_ABIS.toList(),
            "sdkInt" to Build.VERSION.SDK_INT,
            "release" to (Build.VERSION.RELEASE ?: ""),
            "brand" to (Build.BRAND ?: ""),
            "manufacturer" to (Build.MANUFACTURER ?: ""),
            "model" to (Build.MODEL ?: ""),
            "device" to (Build.DEVICE ?: ""),
            "hardware" to (Build.HARDWARE ?: ""),
            "board" to (Build.BOARD ?: ""),
            "securityPatch" to (Build.VERSION.SECURITY_PATCH ?: ""),
            "hasSu" to hasSu,
            "suPath" to (suPath ?: ""),
            "rootManager" to rootMgr,
            "hasBusybox" to (busybox != null),
            "busyboxPath" to (busybox ?: ""),
            "hasTermuxBin" to termuxBin,
            "termuxInstalled" to termuxAppInstalled,
            "shizukuInstalled" to shizukuInstalled,
            "selinux" to selinux,
            "filesDir" to filesDir.absolutePath,
            "cacheDir" to cacheDir.absolutePath,
            "nativeLibDir" to applicationInfo.nativeLibraryDir,
            "externalStorageDir" to extDir,
            "wifiSsid" to wifiSsid,
            "wifiBssid" to wifiBssid,
            "wifiIp" to wifiIp,
            "wifiLinkSpeed" to wifiLinkSpeed,
            "wifiFrequency" to wifiFrequency,
            "cpuCores" to Runtime.getRuntime().availableProcessors(),
            "totalRamBytes" to (stats["totalRamBytes"] ?: 0L),
            "availRamBytes" to (stats["availRamBytes"] ?: 0L),
            "totalStorageBytes" to (stats["totalStorageBytes"] ?: 0L),
            "availStorageBytes" to (stats["availStorageBytes"] ?: 0L)
        )
    }

    private fun collectSystemStats(): Map<String, Any> {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val memInfo = ActivityManager.MemoryInfo()
        am.getMemoryInfo(memInfo)

        val statFs = StatFs(filesDir.absolutePath)
        val totalStorage = statFs.totalBytes
        val availStorage = statFs.availableBytes

        var batteryPct = -1
        var batteryTempC = 0.0
        var batteryCharging = false
        var batteryVoltageMv = 0
        try {
            val intent = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            if (intent != null) {
                val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
                val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, 100)
                if (level >= 0 && scale > 0) {
                    batteryPct = (level * 100) / scale
                }
                batteryTempC = intent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0
                batteryVoltageMv = intent.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0)
                val status = intent.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
                batteryCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                    status == BatteryManager.BATTERY_STATUS_FULL
            }
        } catch (_: Exception) {
        }

        val loadAvg = try {
            File("/proc/loadavg").readText().trim()
        } catch (_: Exception) {
            ""
        }

        return mapOf(
            "totalRamBytes" to memInfo.totalMem,
            "availRamBytes" to memInfo.availMem,
            "lowMemory" to memInfo.lowMemory,
            "totalStorageBytes" to totalStorage,
            "availStorageBytes" to availStorage,
            "batteryPct" to batteryPct,
            "batteryTempC" to batteryTempC,
            "batteryVoltageMv" to batteryVoltageMv,
            "batteryCharging" to batteryCharging,
            "loadAvg" to loadAvg
        )
    }

    @Suppress("DEPRECATION")
    private fun listInstalledPackages(includeSystem: Boolean): List<Map<String, Any>> {
        val pm = packageManager
        val flags = PackageManager.GET_PERMISSIONS
        val packages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags.toLong()))
        } else {
            pm.getInstalledPackages(flags)
        }

        val results = ArrayList<Map<String, Any>>()
        for (pi in packages) {
            val appInfo = pi.applicationInfo ?: continue
            val isSys = (appInfo.flags and ApplicationInfo.FLAG_SYSTEM) != 0
            if (!includeSystem && isSys) continue

            val label = try {
                pm.getApplicationLabel(appInfo).toString()
            } catch (_: Exception) {
                pi.packageName
            }
            val verCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pi.longVersionCode
            } else {
                pi.versionCode.toLong()
            }
            val minSdk = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                appInfo.minSdkVersion
            } else {
                0
            }

            results.add(
                mapOf(
                    "packageName" to pi.packageName,
                    "appName" to label,
                    "versionName" to (pi.versionName ?: ""),
                    "versionCode" to verCode,
                    "isSystem" to isSys,
                    "apkPath" to (appInfo.sourceDir ?: ""),
                    "dataDir" to (appInfo.dataDir ?: ""),
                    "targetSdk" to appInfo.targetSdkVersion,
                    "minSdk" to minSdk,
                    "permissionsCount" to (pi.requestedPermissions?.size ?: 0),
                    "permissions" to (pi.requestedPermissions?.toList() ?: emptyList<String>())
                )
            )
        }
        results.sortBy { (it["appName"] as String).lowercase() }
        return results
    }

    @Suppress("DEPRECATION")
    private fun inspectApk(apkPath: String): Map<String, Any> {
        val file = File(apkPath)
        if (!file.exists()) {
            return mapOf("error" to "APK file not found: $apkPath")
        }

        val infoMap = mutableMapOf<String, Any>(
            "path" to apkPath,
            "sizeBytes" to file.length()
        )

        try {
            val flags = PackageManager.GET_PERMISSIONS or
                PackageManager.GET_ACTIVITIES or
                PackageManager.GET_SERVICES or
                PackageManager.GET_RECEIVERS or
                PackageManager.GET_PROVIDERS
            val pi: PackageInfo? = packageManager.getPackageArchiveInfo(apkPath, flags)
            if (pi != null) {
                pi.applicationInfo?.let { ai ->
                    ai.sourceDir = apkPath
                    ai.publicSourceDir = apkPath
                    infoMap["appName"] = packageManager.getApplicationLabel(ai).toString()
                    infoMap["targetSdk"] = ai.targetSdkVersion
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        infoMap["minSdk"] = ai.minSdkVersion
                    }
                    infoMap["debuggable"] = (ai.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
                    infoMap["allowBackup"] = (ai.flags and ApplicationInfo.FLAG_ALLOW_BACKUP) != 0
                }
                infoMap["packageName"] = pi.packageName
                infoMap["versionName"] = pi.versionName ?: ""
                infoMap["permissions"] = pi.requestedPermissions?.toList() ?: emptyList<String>()
                infoMap["activities"] = pi.activities?.map { "${it.name}${if (it.exported) " [EXPORTED]" else ""}" } ?: emptyList<String>()
                infoMap["services"] = pi.services?.map { "${it.name}${if (it.exported) " [EXPORTED]" else ""}" } ?: emptyList<String>()
                infoMap["receivers"] = pi.receivers?.map { "${it.name}${if (it.exported) " [EXPORTED]" else ""}" } ?: emptyList<String>()
                infoMap["providers"] = pi.providers?.map { "${it.name}${if (it.exported) " [EXPORTED]" else ""}" } ?: emptyList<String>()
            }
        } catch (e: Exception) {
            infoMap["pmError"] = e.message ?: "PackageArchive parse error"
        }

        try {
            ZipFile(file).use { zip ->
                val entries = zip.entries()
                var totalEntries = 0
                val dexFiles = mutableListOf<String>()
                val nativeLibs = mutableListOf<String>()
                val assetsList = mutableListOf<String>()
                while (entries.hasMoreElements()) {
                    val entry = entries.nextElement()
                    totalEntries++
                    val name = entry.name
                    when {
                        name.endsWith(".dex") -> dexFiles.add("$name (${entry.size} B)")
                        name.startsWith("lib/") && name.endsWith(".so") -> nativeLibs.add(name)
                        name.startsWith("assets/") && assetsList.size < 40 -> assetsList.add(name)
                    }
                }
                infoMap["totalZipEntries"] = totalEntries
                infoMap["dexFiles"] = dexFiles
                infoMap["nativeLibs"] = nativeLibs
                infoMap["assetsSample"] = assetsList
            }
        } catch (e: Exception) {
            infoMap["zipError"] = e.message ?: "ZIP parse error"
        }

        return infoMap
    }

    private fun makeExecutable(path: String): Boolean {
        return try {
            val f = File(path)
            if (!f.exists()) return false
            try {
                Os.chmod(path, 493) // 0755 octal
            } catch (_: Exception) {
            }
            f.setExecutable(true, false)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun buildProcessBuilder(
        command: String,
        workingDir: String,
        mode: String,
        rootfsPath: String,
        prootPath: String,
        rishPath: String,
        extraEnv: Map<String, String>
    ): Pair<ProcessBuilder?, String?> {
        val workDirFile = File(workingDir)
        if (!workDirFile.exists()) {
            workDirFile.mkdirs()
        }

        val localBin = File(filesDir, ".101hub/bin").absolutePath
        File(localBin).mkdirs()
        val suBin = detectSuPath() ?: "su"

        val pb: ProcessBuilder = when (mode) {
            "root_chroot" -> {
                if (rootfsPath.isBlank() || !File(rootfsPath).exists()) {
                    return Pair(null, "RootFS path does not exist: $rootfsPath")
                }
                val escapedCmd = command.replace("'", "'\"'\"'")
                val chrootScript =
                    "mkdir -p '$rootfsPath/workspace' '$rootfsPath/dev' '$rootfsPath/proc' '$rootfsPath/sys' '$rootfsPath/tmp'; " +
                        "grep -q ' $rootfsPath/dev ' /proc/mounts || mount --bind /dev '$rootfsPath/dev' 2>/dev/null || true; " +
                        "grep -q ' $rootfsPath/proc ' /proc/mounts || mount -t proc proc '$rootfsPath/proc' 2>/dev/null || true; " +
                        "grep -q ' $rootfsPath/sys ' /proc/mounts || mount --bind /sys '$rootfsPath/sys' 2>/dev/null || true; " +
                        "grep -q ' $rootfsPath/workspace ' /proc/mounts || mount --bind '$workingDir' '$rootfsPath/workspace' 2>/dev/null || true; " +
                        "if [ ! -f '$rootfsPath/etc/resolv.conf' ]; then mkdir -p '$rootfsPath/etc'; printf 'nameserver 1.1.1.1\\nnameserver 8.8.8.8\\n' > '$rootfsPath/etc/resolv.conf'; fi; " +
                        "SHELL_BIN=/bin/sh; [ -x '$rootfsPath/bin/bash' ] && SHELL_BIN=/bin/bash; " +
                        "chroot '$rootfsPath' \$SHELL_BIN -c 'export HOME=/root PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin TERM=xterm-256color; cd /workspace 2>/dev/null || cd /; $escapedCmd'"
                ProcessBuilder(suBin, "-c", chrootScript)
            }
            "root_shell" -> {
                val safeCmd = command.replace("'", "'\"'\"'")
                ProcessBuilder(
                    suBin,
                    "-c",
                    "export PATH=\$PATH:$localBin:/data/data/com.termux/files/usr/bin:/data/adb/magisk; cd '$workingDir' 2>/dev/null; /system/bin/sh -c '$safeCmd'"
                )
            }
            "proot" -> {
                if (prootPath.isBlank() || !File(prootPath).exists()) {
                    return Pair(null, "PRoot binary not found at: $prootPath")
                }
                if (rootfsPath.isBlank() || !File(rootfsPath).exists()) {
                    return Pair(null, "RootFS path does not exist: $rootfsPath")
                }
                makeExecutable(prootPath)
                val etcDir = File("$rootfsPath/etc")
                if (!etcDir.exists()) etcDir.mkdirs()
                val resolv = File(etcDir, "resolv.conf")
                if (!resolv.exists()) {
                    try {
                        resolv.writeText("nameserver 1.1.1.1\nnameserver 8.8.8.8\n")
                    } catch (_: Exception) {
                    }
                }
                File("$rootfsPath/tmp").mkdirs()
                File("$rootfsPath/root").mkdirs()
                val shellBin = if (File("$rootfsPath/bin/bash").exists()) "/bin/bash" else "/bin/sh"
                val args = mutableListOf(
                    prootPath,
                    "-0",
                    "-r", rootfsPath,
                    "-b", "/dev",
                    "-b", "/proc",
                    "-b", "/sys",
                    "-b", "$workingDir:/workspace",
                    "-b", "$workingDir:$workingDir"
                )
                val sdcard = File("/sdcard")
                if (sdcard.exists() && sdcard.canRead()) {
                    args.add("-b")
                    args.add("/sdcard:/sdcard")
                }
                args.addAll(
                    listOf(
                        "-w", "/workspace",
                        shellBin, "-c",
                        "export HOME=/root PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/root/.local/bin TMPDIR=/tmp; $command"
                    )
                )
                ProcessBuilder(args)
            }
            "termux" -> {
                val termuxSh = if (File("/data/data/com.termux/files/usr/bin/bash").exists()) {
                    "/data/data/com.termux/files/usr/bin/bash"
                } else {
                    "/system/bin/sh"
                }
                ProcessBuilder(termuxSh, "-c", command)
            }
            "shizuku" -> {
                val rish = if (rishPath.isNotBlank() && File(rishPath).exists()) {
                    rishPath
                } else {
                    File(filesDir, ".101hub/bin/rish").absolutePath
                }
                if (!File(rish).exists()) {
                    return Pair(null, "Shizuku rish script/binary not found at: $rish")
                }
                makeExecutable(rish)
                ProcessBuilder("/system/bin/sh", rish, "-c", "cd '$workingDir' 2>/dev/null; $command")
            }
            else -> {
                ProcessBuilder("/system/bin/sh", "-c", command)
            }
        }

        pb.directory(workDirFile)
        val env = pb.environment()
        env["HOME"] = workingDir
        env["TMPDIR"] = cacheDir.absolutePath
        env["TERM"] = "xterm-256color"
        val currentPath = env["PATH"] ?: "/system/bin:/system/xbin"
        env["PATH"] = "$localBin:$currentPath:/data/data/com.termux/files/usr/bin"
        if (mode == "proot") {
            env["PROOT_TMP_DIR"] = cacheDir.absolutePath
            env["PROOT_NO_SECCOMP"] = "1"
        }
        if (mode == "termux") {
            env["PREFIX"] = "/data/data/com.termux/files/usr"
            env["LD_LIBRARY_PATH"] = "/data/data/com.termux/files/usr/lib"
        }
        for ((k, v) in extraEnv) {
            env[k] = v
        }

        return Pair(pb, null)
    }

    private fun runShellCommand(
        command: String,
        workingDir: String,
        mode: String,
        rootfsPath: String,
        prootPath: String,
        rishPath: String,
        extraEnv: Map<String, String>,
        timeoutSec: Int
    ): Map<String, Any> {
        return try {
            val (pb, err) = buildProcessBuilder(
                command, workingDir, mode, rootfsPath, prootPath, rishPath, extraEnv
            )
            if (pb == null) {
                return mapOf("exitCode" to -1, "stdout" to "", "stderr" to (err ?: "Invalid mode"))
            }

            val process = pb.start()
            val stdoutSb = StringBuffer()
            val stderrSb = StringBuffer()

            val outThread = Thread {
                try {
                    process.inputStream.bufferedReader().use { r ->
                        val buf = CharArray(4096)
                        var n: Int
                        while (r.read(buf).also { n = it } != -1) {
                            if (stdoutSb.length < 512000) stdoutSb.append(buf, 0, n)
                        }
                    }
                } catch (_: Exception) {
                }
            }
            val errThread = Thread {
                try {
                    process.errorStream.bufferedReader().use { r ->
                        val buf = CharArray(4096)
                        var n: Int
                        while (r.read(buf).also { n = it } != -1) {
                            if (stderrSb.length < 256000) stderrSb.append(buf, 0, n)
                        }
                    }
                } catch (_: Exception) {
                }
            }

            outThread.start()
            errThread.start()

            val timedOut = java.util.concurrent.atomic.AtomicBoolean(false)
            val watchdog = Thread {
                try {
                    Thread.sleep(timeoutSec.coerceIn(5, 600) * 1000L)
                    timedOut.set(true)
                    process.destroy()
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        process.destroyForcibly()
                    }
                } catch (_: InterruptedException) {
                }
            }
            watchdog.start()

            val exitCode = process.waitFor()
            watchdog.interrupt()
            outThread.join(1500)
            errThread.join(1500)

            if (timedOut.get()) {
                stderrSb.append("\n[Command timed out after ${timeoutSec}s]")
            }

            mapOf(
                "exitCode" to exitCode,
                "stdout" to stdoutSb.toString(),
                "stderr" to stderrSb.toString()
            )
        } catch (e: Exception) {
            mapOf(
                "exitCode" to -1,
                "stdout" to "",
                "stderr" to (e.message ?: "Execution error")
            )
        }
    }

    private fun startBackgroundTask(
        command: String,
        workingDir: String,
        mode: String,
        rootfsPath: String,
        prootPath: String,
        rishPath: String,
        extraEnv: Map<String, String>
    ): Map<String, Any> {
        return try {
            val (pb, err) = buildProcessBuilder(
                command, workingDir, mode, rootfsPath, prootPath, rishPath, extraEnv
            )
            if (pb == null) {
                return mapOf("started" to false, "error" to (err ?: "Failed to build process"))
            }
            pb.redirectErrorStream(true)
            val process = pb.start()
            val id = UUID.randomUUID().toString().substring(0, 8)
            val task = ManagedTask(id = id, command = command, mode = mode, process = process)
            tasks[id] = task

            executor.execute {
                try {
                    process.inputStream.bufferedReader().use { r ->
                        val buf = CharArray(2048)
                        var n: Int
                        while (r.read(buf).also { n = it } != -1) {
                            synchronized(task.logBuffer) {
                                if (task.logBuffer.length > 200000) {
                                    task.logBuffer.delete(0, 50000)
                                }
                                task.logBuffer.append(buf, 0, n)
                            }
                        }
                    }
                } catch (_: Exception) {
                }
                val code = try {
                    process.waitFor()
                } catch (_: Exception) {
                    -1
                }
                task.exitCode = code
                task.finished = true
            }

            mapOf("started" to true, "taskId" to id)
        } catch (e: Exception) {
            mapOf("started" to false, "error" to (e.message ?: "Error starting task"))
        }
    }
}
