pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            val localProps = file("local.properties")
            if (localProps.exists()) {
                localProps.inputStream().use { properties.load(it) }
            }
            val fromProps = properties.getProperty("flutter.sdk")
            // A stale local.properties (e.g. committed from another machine)
            // must not break CI: fall back to FLUTTER_ROOT or the flutter
            // executable on PATH when the recorded path does not exist.
            val candidates = listOfNotNull(
                fromProps?.takeIf { java.io.File(it).exists() },
                System.getenv("FLUTTER_ROOT"),
                System.getenv("PATH")?.split(":")?.firstNotNullOfOrNull { dir ->
                    val exe = java.io.File(dir, "flutter")
                    if (exe.exists()) exe.parentFile?.parentFile?.absolutePath else null
                },
                fromProps,
            )
            val flutterSdkPath = candidates.firstOrNull()
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
