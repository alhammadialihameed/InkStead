# Inkstead Text

The reading font of the apps. It is used for document titles, Markdown notes and the reader. Buttons, menus and
other interface text stay in the system font of each device.

Inkstead Text is [Literata](https://github.com/googlefonts/literata) for Latin, Greek and Cyrillic, with the Arabic
of [Markazi Text](https://github.com/BornaIz/markazitext) merged into the same file. One family covers both scripts,
so mixed lines look the same on iPad, Android and HarmonyOS and never depend on what the system picks as a fallback.

| File | Literata | Markazi Text |
|---|---|---|
| `InksteadText-Regular.ttf` | 400, optical size 12 | 400 |
| `InksteadText-Italic.ttf` | 400 italic, optical size 12 | 400 (Arabic has no italic) |
| `InksteadText-SemiBold.ttf` | 600, optical size 12 | 600 |
| `InksteadText-Bold.ttf` | 700, optical size 12 | 700 |

Markazi is drawn small on its em, so its Arabic is scaled by 1.25. At the same point size the Arabic then sits
next to Literata's lowercase without looking smaller. Line heights for Arabic stay taller (`line-height.ar-*` in
the tokens). Hinting is removed; the apps only draw on high-density screens.

## Caveat

The handwriting font of text boxes set to "Handwriting", and of the handwritten lines of the sample notebook
"Welcome to Inkstead", as in the prototypes. [Caveat](https://github.com/googlefonts/caveat) has Latin only; Arabic
handwritten lines use Naskh.

| File | Caveat |
|---|---|
| `Caveat-Medium.ttf` | 500, for lines |
| `Caveat-SemiBold.ttf` | 600, for headings and bold (iPad and Android; HarmonyOS draws bold from 500) |

## Rebuilding

```sh
pip install fonttools==4.60.1
python3 tools/fonts/build.py
```

The script downloads the variable sources from the Google Fonts repository, checks their SHA-256, and writes the
four files here. Copy them into the apps afterwards:

| App | Location |
|---|---|
| iPadOS and iOS | `apple/Inkstead/Resources/Fonts/`, listed under `UIAppFonts` in `apple/Inkstead/Info.plist` |
| Android | `android/app/src/main/res/font/` as `inkstead_text_regular.ttf` and so on |
| HarmonyOS | `harmony/entry/src/main/resources/rawfile/fonts/`, registered at start-up |

Caveat goes to the same places: `Caveat-Medium.ttf` and `Caveat-SemiBold.ttf` on the iPad (also under
`UIAppFonts`), `caveat_medium.ttf`, `caveat_semibold.ttf` and the family `caveat.xml` on Android, and
`Caveat-Medium.ttf` on HarmonyOS.

## License

Both fonts are under the SIL Open Font License 1.1 and neither declares a Reserved Font Name. Inkstead Text is a
Modified Version under that license and is distributed under it, see `OFL-Literata.txt` and
`OFL-MarkaziText.txt`. Caveat is also under the SIL Open Font License 1.1 without a Reserved Font Name; the two weights
are instances of its variable font, distributed under the same license, see `OFL-Caveat.txt`.
