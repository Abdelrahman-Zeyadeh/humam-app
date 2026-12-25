plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // يقرأ google-services.json بهذا المجلد ويولّد ربط Firebase وقت البناء.
    id("com.google.gms.google-services")
}

android {
    namespace = "com.humam.humam_app"
    // `org.goldenquran:tasmee-engine:0.4.9` يشترط compileSdk 37 (بينما targetSdk يبقى كما هو).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        // flutter_local_notifications (لإشعارات الأذان/قيام الليل) يحتاج
        // desugaring مفعّل صراحة — بدونه Gradle يفشل بـ
        // "requires core library desugaring to be enabled".
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.humam.humam_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // `org.goldenquran:tasmee-engine` يشترط minSdk 24.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    // إبقاء نموذج التسميع (model.tsm) غير مضغوط ليُقرأ مباشرة من الـ APK بلا نسخ.
    androidResources {
        noCompress += "tsm"
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // محرك التسميع الرسمي (Golden-Quran/tasmee-engine): الكود + البيانات + النموذج (24.6 MB).
    implementation("org.goldenquran:tasmee-engine:0.5.0")
}
