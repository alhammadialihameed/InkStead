// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ui.InksteadApp

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            InksteadTheme {
                InksteadApp()
            }
        }
    }
}
