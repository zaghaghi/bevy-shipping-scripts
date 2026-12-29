// The app round the game's library (jniLibs/, put there by ship/android.sh). Everything that is
// yours comes from ship.conf through that script (-P...), and the upload key from the environment.
plugins {
    id("com.android.application")
}

fun given(name: String, otherwise: String) = (project.findProperty(name) as String?) ?: otherwise

android {
    // the Java package, the same for every game; the app's own name in the stores is applicationId
    namespace = "ship"
    compileSdk = 36
    ndkVersion = given("ndkVersion", "29.0.14206865")

    defaultConfig {
        applicationId = given("appId", "com.example.game")
        minSdk = 28
        targetSdk = 36
        versionCode = given("versionCode", "1").toInt()
        versionName = given("versionName", "0.0.0")
        ndk { abiFilters += listOf("arm64-v8a", "x86_64") }
        manifestPlaceholders["orientation"] = given("orientation", "fullUser")
        resValue("string", "app_name", given("appName", "Game").replace("\\", "\\\\").replace("'", "\\'"))
        resValue("color", "icon_back", given("iconColor", "#000000"))
    }

    signingConfigs {
        create("upload") {
            System.getenv("ANDROID_UPLOAD_KEYSTORE")?.let {
                storeFile = file(it)
                storePassword = System.getenv("ANDROID_UPLOAD_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_UPLOAD_KEY_ALIAS") ?: "upload"
                keyPassword = storePassword
            }
        }
    }

    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
            val mine = System.getenv("ANDROID_UPLOAD_KEYSTORE") != null
            signingConfig = signingConfigs.getByName(if (mine) "upload" else "debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    // One Kotlin standard library: AndroidX brings two (the jdk7 and jdk8 parts of an older one).
    implementation(platform("org.jetbrains.kotlin:kotlin-bom:1.8.22"))
    implementation("androidx.appcompat:appcompat:1.7.1")
    implementation("androidx.core:core:1.16.0")
    // the version android-activity 0.6 is built for
    implementation("androidx.games:games-activity:4.4.0")
}
