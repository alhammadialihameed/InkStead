// SPDX-License-Identifier: GPL-3.0-or-later

buildscript {
    repositories {
        mavenCentral()
    }
    dependencies {
        // AGP 9 brings Kotlin Gradle plugin 2.2.10; this raises it to the catalog version so
        // that it matches the Compose compiler plugin.
        classpath(libs.kotlin.gradle.plugin)
    }
}

plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.android.library) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.ksp) apply false
}
