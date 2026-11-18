// SPDX-License-Identifier: GPL-3.0-or-later

// InkDesign, the design system's code library on Android (#240): exactly one piece of code per
// element of design/elements, named Ink… (InkButton, InkSwitch), plus the tokens generated from
// design/tokens. The app passes only content, variant and state; colors, fonts, sizes and padding
// belong to the element. Empty for now: the elements move in during Phase 3.

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "org.inkstead.inkdesign"
    compileSdk = 36

    defaultConfig {
        minSdk = 29
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)

    testImplementation(libs.junit)
}
