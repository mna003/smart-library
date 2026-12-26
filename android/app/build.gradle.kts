import java.util.Properties
import java.security.KeyStore
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningPropertiesFile = rootProject.file("key.properties")
val releaseSigningProperties = Properties().apply {
    if (releaseSigningPropertiesFile.isFile) {
        releaseSigningPropertiesFile.inputStream().use { stream -> load(stream) }
    }
}
val releaseSigningKeys = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val releaseBuildRequested = gradle.startParameter.taskNames.any { requestedTask ->
    val taskName = requestedTask.substringAfterLast(':')
    taskName.contains("release", ignoreCase = true) &&
        listOf("assemble", "bundle", "package").any {
            taskName.startsWith(it, ignoreCase = true)
        }
}

if (releaseBuildRequested) {
    if (!releaseSigningPropertiesFile.isFile) {
        throw GradleException(
            "Release signing credentials are missing. Create android/key.properties " +
                "with storeFile, storePassword, keyAlias, and keyPassword. " +
                "Debug builds do not require release credentials."
        )
    }
    val missingSigningKeys = releaseSigningKeys.filter {
        releaseSigningProperties.getProperty(it).isNullOrBlank()
    }
    if (missingSigningKeys.isNotEmpty()) {
        throw GradleException(
            "Release signing credentials are incomplete in android/key.properties. " +
                "Missing properties: ${missingSigningKeys.joinToString()}."
        )
    }
    val configuredKeystore = rootProject.file(
        releaseSigningProperties.getProperty("storeFile")
    )
    if (!configuredKeystore.isFile) {
        throw GradleException(
            "The release keystore configured by android/key.properties does not exist. " +
                "Check the storeFile path."
        )
    }
}

val validateReleaseSigningCredentials = tasks.register("validateReleaseSigningCredentials") {
    doLast {
        val storePassword = releaseSigningProperties.getProperty("storePassword")
        val keyPassword = releaseSigningProperties.getProperty("keyPassword")
        val keyAlias = releaseSigningProperties.getProperty("keyAlias")
        val storePasswordChars = storePassword.toCharArray()
        val keyPasswordChars = keyPassword.toCharArray()
        try {
            val keystore = KeyStore.getInstance("JKS")
            FileInputStream(
                rootProject.file(releaseSigningProperties.getProperty("storeFile"))
            ).use { input -> keystore.load(input, storePasswordChars) }
            if (!keystore.isKeyEntry(keyAlias)) {
                throw GradleException(
                    "The configured release key alias is missing or is not a private-key entry. " +
                        "Check keyAlias in android/key.properties."
                )
            }
            if (keystore.getKey(keyAlias, keyPasswordChars) == null) {
                throw GradleException(
                    "The configured release key could not be unlocked. " +
                        "Check keyPassword in android/key.properties."
                )
            }
        } catch (error: GradleException) {
            throw error
        } catch (_: Exception) {
            throw GradleException(
                "The configured release keystore or key could not be validated. Check " +
                    "storeFile, storePassword, keyAlias, and keyPassword in " +
                    "android/key.properties. Secret values are not logged."
            )
        } finally {
            storePasswordChars.fill('\u0000')
            keyPasswordChars.fill('\u0000')
        }
    }
}

tasks.configureEach {
    if (name == "validateSigningRelease") {
        dependsOn(validateReleaseSigningCredentials)
    }
}

android {
    namespace = "com.smartlibrary.smart_library"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.smartlibrary.smart_library"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        multiDexEnabled = true
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (releaseSigningPropertiesFile.isFile) {
                storeFile = rootProject.file(
                    releaseSigningProperties.getProperty("storeFile")
                )
                storePassword = releaseSigningProperties.getProperty("storePassword")
                keyAlias = releaseSigningProperties.getProperty("keyAlias")
                keyPassword = releaseSigningProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
