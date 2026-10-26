// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * @font-face rules for HTML in a Web component, from the bundled Inkstead Text rawfiles. Kept
 * apart from ReadingFont so the reading page stays free of ArkUI imports (and testable).
 */
export function readingFontCss(): string {
  return `
@font-face { font-family: "Inkstead Text"; font-weight: 400; src: url("resource://rawfile/fonts/InksteadText-Regular.ttf"); }
@font-face { font-family: "Inkstead Text"; font-weight: 400; font-style: italic; src: url("resource://rawfile/fonts/InksteadText-Italic.ttf"); }
@font-face { font-family: "Inkstead Text"; font-weight: 600; src: url("resource://rawfile/fonts/InksteadText-SemiBold.ttf"); }
@font-face { font-family: "Inkstead Text"; font-weight: 700; src: url("resource://rawfile/fonts/InksteadText-Bold.ttf"); }
`;
}
