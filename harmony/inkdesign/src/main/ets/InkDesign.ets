// SPDX-License-Identifier: GPL-3.0-or-later

// InkDesign, the design system's code library on HarmonyOS (#240): exactly one piece of code per
// element of design/elements, named Ink… (InkButton, InkSwitch), plus the tokens generated from
// design/tokens. The app passes only content, variant and state; colors, fonts, sizes and padding
// belong to the element. Screens outside this module use these instead of raw ArkUI controls
// (tools/design/check_raw_controls.py). The elements move in during Phase 3; until then InkButton,
// InkTextField, InkSegmented and InkPicker are provisional wrappers (#185, pending #308).

export class InkDesign {
  /** The element pages this library follows. */
  static readonly ELEMENTS_DIR: string = 'design/elements';
}
