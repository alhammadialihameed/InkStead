// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.display.ComfortTint
import org.inkstead.app.display.DisplayRules
import org.inkstead.app.display.EyeComfort
import org.inkstead.app.display.ToolbarChoices
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.display.ToolbarSetup
import org.inkstead.core.ToolbarLayout
import org.inkstead.core.ToolbarOffer
import org.inkstead.core.ToolbarPosition
import org.inkstead.core.eyeComfortMinutesToChange
import org.inkstead.core.eyeComfortParse
import org.inkstead.core.eyeComfortTint
import org.inkstead.core.pressureCurveName as ffiPressureCurveName
import org.inkstead.core.pressureCurveSamples as ffiPressureCurveSamples
import org.inkstead.core.toolbarLayoutClean
import org.inkstead.core.toolbarLayoutDefault
import org.inkstead.core.toolbarLayoutJson
import org.inkstead.core.toolbarLayoutParse
import org.inkstead.core.EyeComfort as FfiEyeComfort
import org.inkstead.core.eyeComfortJson as ffiEyeComfortJson
import org.inkstead.core.looksLikeEink as ffiLooksLikeEink

/**
 * The M9 display API of the bindings (the custom toolbar, eye comfort and e-ink detection)
 * adapted to [DisplayRules]. Compiled only when the bindings have it; DisplayBridge loads it by
 * name.
 */
object NativeDisplay : DisplayRules {
    private fun ToolbarChoices.ffi() = ToolbarOffer(available, defaults, required)

    private fun ToolbarSetup.ffi() = ToolbarLayout(
        tools,
        when (placement) {
            ToolbarPlacement.Top -> ToolbarPosition.Top
            ToolbarPlacement.Left -> ToolbarPosition.Left
            ToolbarPlacement.Right -> ToolbarPosition.Right
            ToolbarPlacement.Floating -> ToolbarPosition.Bottom
        },
    )

    // The bottom dock is this app's bottom-centre tray (Floating). A freely placed tray shows
    // there too until the pen tray drag lands.
    private fun ToolbarLayout.app() = ToolbarSetup(
        tools,
        when (position) {
            ToolbarPosition.Top -> ToolbarPlacement.Top
            ToolbarPosition.Left -> ToolbarPlacement.Left
            ToolbarPosition.Right -> ToolbarPlacement.Right
            ToolbarPosition.Bottom, is ToolbarPosition.Floating -> ToolbarPlacement.Floating
        },
    )

    private fun EyeComfort.ffi() = FfiEyeComfort(on, strength, scheduled, fromMinute.toUInt(), toMinute.toUInt())

    private fun FfiEyeComfort.app() = EyeComfort(on, strength, scheduled, fromMinute.toInt(), toMinute.toInt())

    private fun Int.minute(): UInt = Math.floorMod(this, 24 * 60).toUInt()

    override fun parseToolbar(json: String?, choices: ToolbarChoices) = toolbarLayoutParse(json, choices.ffi()).app()

    override fun defaultToolbar(choices: ToolbarChoices) = toolbarLayoutDefault(choices.ffi()).app()

    override fun cleanToolbar(setup: ToolbarSetup, choices: ToolbarChoices) = toolbarLayoutClean(setup.ffi(), choices.ffi()).app()

    override fun toolbarJson(setup: ToolbarSetup): String = toolbarLayoutJson(setup.ffi())

    override fun parseEyeComfort(json: String?) = eyeComfortParse(json).app()

    override fun eyeComfortJson(comfort: EyeComfort): String = ffiEyeComfortJson(comfort.ffi())

    override fun tint(comfort: EyeComfort, minute: Int): ComfortTint =
        eyeComfortTint(comfort.ffi(), minute.minute()).let { ComfortTint(it.red, it.green, it.blue, it.alpha) }

    override fun minutesToChange(comfort: EyeComfort, minute: Int): Int? =
        eyeComfortMinutesToChange(comfort.ffi(), minute.minute())?.toInt()

    override fun looksLikeEink(manufacturer: String, brand: String, model: String, device: String) =
        ffiLooksLikeEink(manufacturer, brand, model, device)

    override fun pressureCurveName(curve: String?): String = ffiPressureCurveName(curve)

    override fun pressureCurveSamples(curve: String?, n: Int): FloatArray =
        ffiPressureCurveSamples(curve, n.coerceIn(2, 1024).toUInt()).toFloatArray()
}
