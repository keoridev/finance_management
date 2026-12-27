import java.util.Properties

// The app for the watch. It is built only when asked for:
// ./gradlew :wear:assembleRelease
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

val flutterVersion = Properties().apply {
    rootProject.file("local.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}

android {
    namespace = "com.example.finance_management.wear"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The phone and the watch talk only when the id and the key are the same.
        applicationId = "com.example.finance_management"
        minSdk = 30
        targetSdk = 35
        // Of two apps with one id the watch has to have its own numbers.
        versionCode = 1_000_000 + (flutterVersion.getProperty("flutter.versionCode")?.toInt() ?: 1)
        versionName = flutterVersion.getProperty("flutter.versionName") ?: "1.0"
    }

    // One copy of the font for the phone and the watch.
    sourceSets["main"].assets.srcDir("../../assets/fonts")
    androidResources { ignoreAssetsPattern = "Unbounded*:OFL-Unbounded*" }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    implementation("androidx.wear.watchface:watchface-complications-data-source:1.2.1")
    implementation("androidx.wear.tiles:tiles:1.5.0")
    implementation("androidx.wear.protolayout:protolayout:1.3.0")
    implementation("com.google.guava:guava:33.4.0-android")
    testImplementation("junit:junit:4.13.2")
}
