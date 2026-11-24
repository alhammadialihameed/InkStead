// SPDX-License-Identifier: GPL-3.0-or-later

// InkDesign, the design system's code library on Android (#240): exactly one piece of code per
// element of design/elements, named Ink… (InkButton, InkSwitch), plus the tokens generated from
// design/tokens. The app passes only content, variant and state; colors, fonts, sizes and padding
// belong to the element. Phase 3 moves the elements in, group by group (Controls first).

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "org.inkstead.inkdesign"
    compileSdk = 36

    defaultConfig {
        minSdk = 29
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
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
    // The tokens, the theme and the elements are on Material 3 (Expressive where an element asks for it).
    api(platform(libs.androidx.compose.bom))
    api(libs.androidx.compose.ui)
    api(libs.androidx.compose.material3)
    // Back closes a side panel (BackHandler).
    implementation(libs.androidx.activity.compose)

    testImplementation(libs.junit)

    // Semantics tests of each element in the six themes and the window sizes (phone, tablet,
    // foldable inner and outer screen), on one device.
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.ext.junit)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
