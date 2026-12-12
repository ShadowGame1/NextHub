plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("org.jetbrains.kotlin.plugin.compose")
}

val releaseApplicationId =
    providers.environmentVariable("NEXTHUB_APPLICATION_ID").orNull?.trim().orEmpty()
val releaseUpdateRepository =
    providers.environmentVariable("NEXTHUB_GITHUB_REPOSITORY").orNull?.trim().orEmpty()
val releaseStoreFilePath =
    providers.environmentVariable("NEXTHUB_KEYSTORE_PATH").orNull?.trim()
val releaseStorePassword =
    providers.environmentVariable("NEXTHUB_KEYSTORE_PASSWORD").orNull
val releaseKeyAlias =
    providers.environmentVariable("NEXTHUB_KEY_ALIAS").orNull?.trim()
val releaseKeyPassword =
    providers.environmentVariable("NEXTHUB_KEY_PASSWORD").orNull
val releaseStoreFile = releaseStoreFilePath?.takeIf { it.isNotEmpty() }?.let { file(it) }
val releaseSigningReady =
    releaseStoreFile?.isFile == true &&
        !releaseStorePassword.isNullOrBlank() &&
        !releaseKeyAlias.isNullOrBlank() &&
        !releaseKeyPassword.isNullOrBlank()
val releaseBuildRequested =
    gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
val validApplicationId =
    releaseApplicationId.matches(Regex("^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+$")) &&
        !releaseApplicationId.startsWith("com.example.")
val validUpdateRepository =
    releaseUpdateRepository.matches(Regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$"))

if (releaseBuildRequested) {
    check(validApplicationId) {
        "Set NEXTHUB_APPLICATION_ID to the permanent reverse-DNS Android package ID before making a release build."
    }
    check(releaseSigningReady) {
        "Configure NEXTHUB_KEYSTORE_PATH, NEXTHUB_KEYSTORE_PASSWORD, NEXTHUB_KEY_ALIAS, and NEXTHUB_KEY_PASSWORD before making a release build."
    }
    check(validUpdateRepository) {
        "Set NEXTHUB_GITHUB_REPOSITORY to OWNER/REPOSITORY before making a release build."
    }
}

android {
    namespace = "com.example.nexthub"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // The phone/tablet app. The TV app is a separate project (nexthub-tv)
    // that shares the nexthub_core package.
    defaultConfig {
        applicationId = releaseApplicationId.ifBlank { "com.example.nexthub" }
        manifestPlaceholders["appLabel"] = "NextHub"
        minSdk = maxOf(flutter.minSdkVersion, 26)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningReady) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildFeatures {
        compose = true
    }

    buildTypes {
        release {
            if (releaseSigningReady) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2024.02.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.activity:activity-compose:1.8.2")

    // 👇 أضف المكتبتين دول عشان يتعرف على ViewTreeLifecycleOwner و ViewTreeSavedStateRegistryOwner
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.7.0")
    implementation("androidx.savedstate:savedstate-ktx:1.2.1")
}
