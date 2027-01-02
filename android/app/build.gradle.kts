import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: read from android/key.properties (gitignored).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "io.github.nickbanana.vaulttrip"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications 需要（排程通知用到 java.time）
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "io.github.nickbanana.vaulttrip"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Read Google Maps API Key from local.properties
        val localProperties = Properties()
        val localPropertiesFile = rootProject.file("local.properties")
        if (localPropertiesFile.exists()) {
            localPropertiesFile.inputStream().use { localProperties.load(it) }
        }
        manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = localProperties.getProperty("GOOGLE_MAPS_API_KEY", "")

        manifestPlaceholders["appLabel"] = "蕉遊"
        // AI 連結的路徑，要和 lib/services/ai/ai_link.dart 一致
        manifestPlaceholders["appLinkPath"] = "/trip"

        // Patrol（e2e 測試）用的 instrumentation runner；每個測試前清空 App 資料。
        testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"
        // 實機上不想每個測試都重選資料夾時，設環境變數 E2E_KEEP_DATA=1 保留 App 資料
        testInstrumentationRunnerArguments["clearPackageData"] =
            if (System.getenv("E2E_KEEP_DATA") == "1") "false" else "true"
    }

    testOptions {
        execution = "ANDROIDX_TEST_ORCHESTRATOR"
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            // debug／e2e 版與 Play 安裝的正式版並存（各有各的設定與資料夾授權），
            // 測試不會動到手機上正式版的資料。release 的 applicationId 不變。
            applicationIdSuffix = ".e2e"
            // 名稱與圖示（src/debug/res 的紅色底）和正式版分開
            manifestPlaceholders["appLabel"] = "蕉遊 測試版"
            // 路徑和正式版不同，兩版同時裝時各開各的連結
            manifestPlaceholders["appLinkPath"] = "/trip-test"
        }
        // 量效能用的 profile 建置（flutter build apk --profile）也是測試版，不碰正式版
        getByName("profile") {
            applicationIdSuffix = ".e2e"
            manifestPlaceholders["appLabel"] = "蕉遊 測試版"
            manifestPlaceholders["appLinkPath"] = "/trip-test"
        }
        release {
            // Use the upload key when key.properties exists; otherwise fall back to debug
            // so `flutter run --release` still works on machines without the keystore.
            signingConfig = if (keystorePropertiesFile.exists()) {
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
    androidTestUtil("androidx.test:orchestrator:1.5.1")
}

flutter {
    source = "../.."
}
