plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.hanif.jobhub"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.hanif.jobhub"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val keystorePath = System.getenv("KEYSTORE_PATH") ?: "job-hub.jks"
            storeFile = file(keystorePath)
            storePassword = System.getenv("STORE_PASSWORD")
            keyAlias = System.getenv("ALIAS")
            keyPassword = System.getenv("KEY_PASSWORD")
        }
    }

    buildTypes {
        release {
            // CI provides KEYSTORE_PATH/STORE_PASSWORD/ALIAS/KEY_PASSWORD secrets.
            // Local builds without them fall back to debug signing.
            signingConfig = if (System.getenv("STORE_PASSWORD") != null) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

// Launcher icon: source image stored as base64 text (launcher_icon.b64)
// because binary files cannot be pushed through the snapshot connector.
// Regenerates every density plus the adaptive foreground before build.
tasks.register("generateLauncherIcons") {
    doLast {
        val b64 = project.file("launcher_icon.b64").readText()
        val bytes = java.util.Base64.getMimeDecoder().decode(b64)
        val master = javax.imageio.ImageIO.read(java.io.ByteArrayInputStream(bytes))
        val densities = mapOf("mdpi" to 48, "hdpi" to 72, "xhdpi" to 96, "xxhdpi" to 144, "xxxhdpi" to 192)
        for ((density, px) in densities) {
            val dir = project.file("src/main/res/mipmap-" + density)
            dir.mkdirs()
            val full = java.awt.image.BufferedImage(px, px, java.awt.image.BufferedImage.TYPE_INT_ARGB)
            full.createGraphics().drawImage(master, 0, 0, px, px, null)
            javax.imageio.ImageIO.write(full, "png", java.io.File(dir, "ic_launcher.png"))
            val fgSize = px * 108 / 48
            val fg = java.awt.image.BufferedImage(fgSize, fgSize, java.awt.image.BufferedImage.TYPE_INT_ARGB)
            val inner = (fgSize * 0.8).toInt()
            val off = (fgSize - inner) / 2
            fg.createGraphics().drawImage(master, off, off, inner, inner, null)
            javax.imageio.ImageIO.write(fg, "png", java.io.File(dir, "ic_launcher_foreground.png"))
        }
    }
}
afterEvaluate {
    tasks.named("preBuild").configure { dependsOn("generateLauncherIcons") }
}
