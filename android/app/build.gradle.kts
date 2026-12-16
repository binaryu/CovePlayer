import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.coveplayer.app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.coveplayer.app"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val releaseKeystorePath = System.getenv("COVE_KEYSTORE_PATH")
    val releaseKeystorePassword = System.getenv("COVE_KEYSTORE_PASSWORD")
    val releaseKeyAlias = System.getenv("COVE_KEY_ALIAS")
    val releaseKeyPassword = System.getenv("COVE_KEY_PASSWORD")
    val hasReleaseSigning = listOf(
        releaseKeystorePath,
        releaseKeystorePassword,
        releaseKeyAlias,
        releaseKeyPassword,
    ).all { !it.isNullOrBlank() }

    signingConfigs {
        create("coveRelease") {
            if (hasReleaseSigning) {
                storeFile = file(releaseKeystorePath!!)
                storePassword = releaseKeystorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("coveRelease")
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

val libassAndroidArchive by configurations.creating {
    isCanBeConsumed = false
    isTransitive = false
}

// MDK 也使用 libass.so；隔离 Media3 的版本，避免两个播放器互相替换原生库。
val isolatedLibassAndroid by tasks.registering {
    val output = layout.buildDirectory.file("generated/libass/ass-kt-isolated.aar")
    inputs.files(libassAndroidArchive)
    outputs.file(output)
    doLast {
        val originalName = "libass.so\u0000".toByteArray(Charsets.US_ASCII)
        val isolatedName = "libcas.so\u0000".toByteArray(Charsets.US_ASCII)
        val destination = output.get().asFile
        destination.parentFile.mkdirs()
        ZipFile(libassAndroidArchive.singleFile).use { source ->
            ZipOutputStream(destination.outputStream().buffered()).use { result ->
                source.entries().asSequence().forEach { entry ->
                    if (entry.name.startsWith("jni/") && entry.name.endsWith("/libc++_shared.so")) {
                        return@forEach
                    }
                    val isLibass = entry.name.startsWith("jni/") && entry.name.endsWith("/libass.so")
                    val isBinding = entry.name.startsWith("jni/") && entry.name.endsWith("/libasskt.so")
                    val name = if (isLibass) entry.name.removeSuffix("libass.so") + "libcas.so" else entry.name
                    result.putNextEntry(ZipEntry(name))
                    if (!entry.isDirectory) {
                        val bytes = source.getInputStream(entry).use { it.readBytes() }
                        if (isLibass || isBinding) {
                            var matches = 0
                            for (index in 0..bytes.size - originalName.size) {
                                if (bytes[index] == originalName[0] &&
                                    originalName.indices.all { bytes[index + it] == originalName[it] }) {
                                    isolatedName.copyInto(bytes, index)
                                    matches++
                                }
                            }
                            check(matches == 1) { "Unexpected libass reference in ${entry.name}" }
                        }
                        result.write(bytes)
                    }
                    result.closeEntry()
                }
            }
        }
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-cast-framework:22.3.1")
    implementation("androidx.media3:media3-exoplayer:1.11.1")
    implementation("androidx.media3:media3-exoplayer-dash:1.11.1")
    implementation("androidx.media3:media3-exoplayer-hls:1.11.1")
    implementation("androidx.media3:media3-ui:1.11.1")
    implementation("androidx.media3:media3-session:1.11.1")
    implementation("androidx.media3:media3-database:1.11.1")
    implementation("androidx.media3:media3-datasource:1.11.1")
    implementation("androidx.media3:media3-datasource-okhttp:1.11.1")
    implementation("androidx.media3:media3-extractor:1.11.1")
    implementation("io.put:media3-ffmpeg-decoder:1.11.1+1")
    add(libassAndroidArchive.name, "io.github.peerless2012:ass-kt:0.6.0-beta01@aar")
    implementation("io.github.peerless2012:ass-media:0.6.0-beta01") {
        exclude(group = "io.github.peerless2012", module = "ass-kt")
    }
    implementation(files(isolatedLibassAndroid))
}

flutter {
    source = "../.."
}
