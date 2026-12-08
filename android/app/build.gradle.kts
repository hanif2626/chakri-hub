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

// Launcher icon: the source image is stored as base64 text (launcher_icon.b64)
// because binary files cannot be pushed through the snapshot connector.
// This task regenerates every density (plus the adaptive-icon foreground)
// from that image before each build.
val generateLauncherIcons by tasks.registering {
    val b64File = project.layout.projectDirectory.file("launcher_icon.b64")
    val resDir = project.layout.projectDirectory.dir("src/main/res")
    inputs.file(b64File)
    doLast {
        val bytes = java.util.Base64.getMimeDecoder()
            .decode(b64File.asFile.readText())
        val master = javax.imageio.ImageIO.read(java.io.ByteArrayInputStream(bytes))
        fun scaled(size: Int, insetFraction: Double): java.awt.image.BufferedImage {
            val canvas = java.awt.image.BufferedImage(
                size, size, java.awt.image.BufferedImage.TYPE_INT_ARGB)
            val g = canvas.createGraphics()
            g.setRenderingHint(java.awt.RenderingHints.KEY_INTERPOLATION,
                java.awt.RenderingHints.VALUE_INTERPOLATION_BICUBIC)
            val inner = (size * insetFraction).toInt()
            val off = (size - inner) / 2
            g.drawImage(master, off, off, inner, inner, null)
            g.dispose()
            return canvas
        }
        val densities = mapOf(
            "mdpi" to 48, "hdpi" to 72, "xhdpi" to 96,
            "xxhdpi" to 144, "xxxhdpi" to 192)
        for ((density, px) in densities) {
            val dir = resDir.dir("mipmap-$density").asFile
            dir.mkdirs()
            javax.imageio.ImageIO.write(scaled(px, 1.0), "png",
                java.io.File(dir, "ic_launcher.png"))
            javax.imageio.ImageIO.write(scaled(px * 108 / 48, 0.80), "png",
                java.io.File(dir, "ic_launcher_foreground.png"))
        }
    }
}
tasks.matching { it.name == "preBuild" }.configureEach { dependsOn(generateLauncherIcons) }
