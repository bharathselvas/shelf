import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ---------------------------------------------------------------------------
// Release signing
//
// Release signing credentials are NEVER stored in this repository. They are
// supplied from outside the build, in one of two ways:
//
//   1. android/key.properties  (git-ignored; see key.properties.example)
//        storeFile=...
//        storePassword=...
//        keyAlias=...
//        keyPassword=...
//
//   2. Environment variables (preferred for CI, where no file is checked out)
//        SHELF_KEYSTORE_STORE_FILE
//        SHELF_KEYSTORE_STORE_PASSWORD
//        SHELF_KEYSTORE_KEY_ALIAS
//        SHELF_KEYSTORE_KEY_PASSWORD
//
// If release credentials are absent, release tasks fail with an explicit error
// instead of silently signing with the debug key.
// ---------------------------------------------------------------------------
val releaseSigningKeys = listOf(
    "storeFile" to "SHELF_KEYSTORE_STORE_FILE",
    "storePassword" to "SHELF_KEYSTORE_STORE_PASSWORD",
    "keyAlias" to "SHELF_KEYSTORE_KEY_ALIAS",
    "keyPassword" to "SHELF_KEYSTORE_KEY_PASSWORD",
)

val releaseSigningPropertiesFile = rootProject.file("key.properties")
val releaseSigningProperties = Properties().apply {
    if (releaseSigningPropertiesFile.exists()) {
        FileInputStream(releaseSigningPropertiesFile).use { load(it) }
    }
}

fun releaseSigningValue(key: String): String? {
    val fromFile = releaseSigningProperties.getProperty(key)?.trim()
    if (!fromFile.isNullOrEmpty()) return fromFile
    val envName = releaseSigningKeys.first { it.first == key }.second
    val fromEnv = System.getenv(envName)?.trim()
    return fromEnv?.takeIf { it.isNotEmpty() }
}

val missingReleaseSigningKeys = releaseSigningKeys.map { it.first }
    .filter { releaseSigningValue(it) == null }

// ---------------------------------------------------------------------------
// Store builds (F-Droid)
//
// `flutter build apk --release --dart-define=SHELF_UPDATES=false` makes a build
// that cannot update itself: the Dart side skips the updater, and the install
// permission and its file provider are removed from the manifest
// (src/noupdater/AndroidManifest.xml). Such a build is signed by the store that
// distributes it, so it needs no signing credentials here.
//
// Flutter hands every --dart-define to Gradle as the base64, comma-separated
// `dart-defines` property, which is how one flag drives both halves.
// ---------------------------------------------------------------------------
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?)
        ?.split(',')
        ?.filter { it.isNotEmpty() }
        ?.map { String(Base64.getDecoder().decode(it)) }
        ?.associate { it.substringBefore('=') to it.substringAfter('=', "") }
        ?: emptyMap()
val updatesEnabled = dartDefines["SHELF_UPDATES"] != "false"

android {
    // Application identity. This is a neutral project identifier, not a claim of
    // ownership over any real domain. Confirm or replace it with the project's
    // final store identity before distribution (see README).
    namespace = "app.shelf.reader"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.shelf.reader"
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
        if (missingReleaseSigningKeys.isEmpty()) {
            create("release") {
                storeFile = file(releaseSigningValue("storeFile")!!)
                storePassword = releaseSigningValue("storePassword")
                keyAlias = releaseSigningValue("keyAlias")
                keyPassword = releaseSigningValue("keyPassword")
            }
        }
    }

    // Android's build tools can add a list of dependencies that only Google can
    // decrypt. F-Droid rejects APKs that carry it, and nothing here uses it.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    if (!updatesEnabled) {
        sourceSets.getByName("release").manifest.srcFile("src/noupdater/AndroidManifest.xml")
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".phase2qa"
        }
        // Profile (AOT, release-speed) builds are for on-device QA: they share
        // the debug key and the QA package, so they install over the debug
        // build with its data and never collide with the real app.
        maybeCreate("profile").apply {
            applicationIdSuffix = ".phase2qa"
        }
        release {
            // Intentionally NOT defaulted to the debug signing config. A release
            // build without proper credentials must fail loudly rather than
            // produce an artifact signed with a throwaway key.
            if (missingReleaseSigningKeys.isEmpty()) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

// Guard rail: any release task without complete credentials fails with an
// actionable message. Debug builds are unaffected.
val validateReleaseSigning by tasks.registering {
    group = "verification"
    description = "Fails if release signing credentials are missing or incomplete."
    doLast {
        if (updatesEnabled && missingReleaseSigningKeys.isNotEmpty()) {
            throw GradleException(
                buildString {
                    appendLine("Release signing credentials are missing or incomplete.")
                    appendLine("Missing: ${missingReleaseSigningKeys.joinToString(", ")}")
                    appendLine()
                    appendLine("Provide them either as android/key.properties (git-ignored,")
                    appendLine("see android/key.properties.example) or via environment variables:")
                    releaseSigningKeys.forEach { (key, env) ->
                        appendLine("  $env  ->  $key")
                    }
                    appendLine()
                    appendLine("Refusing to build a release artifact signed with the debug key.")
                }
            )
        }
    }
}

tasks.matching { it.name == "assembleRelease" || it.name == "bundleRelease" }
    .configureEach { dependsOn(validateReleaseSigning) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}