# Videos on the page (a clip next to the notes about it)

Feature specs: PAG-27 (videos on the page), AUD-01 (ink tied to a time), UI-14 (picture in picture), UI-23 (nothing
plays by itself), Q-PAG-16 (copied up to 500 MB, linked above). Designs: flow 2 "M12 additions": `Insert: sticky
note and video` (Insert › Video, marked New), `Video on the page` (a frame with the first image, a play button and
"12:14", the title under it) and `Video playing, ink linked` (playing at 4:07, ink written meanwhile with "Linked to
4:07"); the same under each platform switch, tablets and phones.

## Behaviour

- **T1 Insert.** Insert › Video picks a video from Files (iPad, iPhone, Android) or the gallery (HarmonyOS); the camera next, see below. A video up to
  500 MB is copied into the notebook's `assets/`; it lands as a frame 320 pt wide in the video's shape, showing its
  first image, a play button and its length. A bigger one is not copied: the app says so (a file link, PAG-12, is the
  way to keep it).
- **T2 Play in place.** A tap on the frame plays it in place, a tap pauses it. The frame moves, scales and turns like an
  image. Videos never play by themselves (UI-23), also not after a reopen or a sync.
- **T3 Ink tied to the time.** While a video plays, ink written on the same page is tied to its playing time (the
  stroke field `video`: `{ "media": <video id>, "at": <ms> }`, as AUD-01 ties ink to a recording). A tap on that ink
  later plays the video from there. When the video is deleted, the ink stays and is no longer tied.
- **T4 The frame in previews and export.** The page's SVG preview and the PDF export show the frame with its first
  image and length; the video itself stays in the notebook.
- **T5 Screen readers** read "Video, 12:14, <title>"; activating it plays or pauses.

## Platform guidelines

- **Apple** (HIG *Playing video*: play in place or full screen, the system player's controls, picture in picture
  for long videos; never autoplay with sound; HIG *Accessibility*: the frame is one element with its length).
  AVFoundation (`AVPlayerLayer` in the page view, so it zooms and turns with the page), first image with
  `AVAssetImageGenerator`.
- **Android** (Material 3 and *Media3*: a `PlayerView`-like surface where the content is, play/pause on tap; the
  system's picture in picture for the activity; TalkBack reads the length). The platform `VideoView` plays in place
  (no new library), the first image from `MediaMetadataRetriever`.
- **HarmonyOS** (HDS *视频* video: tap to play, the system's controls; *通用应用 UX 体验标准*: 48 vp targets). The
  ArkUI `Video` component plays in place, the first image from `AVImageGenerator`.

## Owner's feedback (#251)

None for this tool (new in M12).

## Questions for the owner

- **Open large and picture in picture** (PAG-27 item 2) need a menu item and the system's PiP button: new controls,
  they wait for the design-system element pages (#308–#341).
- **Photos and the camera** as sources need their pickers' video modes (new sheets); Files comes first.

## Not built yet (follow-ups)

- The edge cases' frames: "Can't play here" with "Open in another app", "Downloading" while another device has not
  fetched the file, and E-ink mode's first image with its explanation.
- Syncing videos over Wi-Fi only (the blob sync's setting, SYN-18) and the 500 MB setting on a Settings screen.
- The "Linked to 4:07" label next to tied ink (`Video playing, ink linked`).

## Tests

| Behaviour | Core | Apple | Android | HarmonyOS |
|---|---|---|---|---|
| T1 insert, size, shape | `objects::video` `a_new_frame_takes_the_videos_shape`, `big_files_are_linked_instead`; `edit::objects` `a_video_is_added_with_its_defaults` | `VideoTests.testAFrameTakesTheVideosShapeAndLength`, `PhoneToolsUITests.testMoreToolsInsertsAStickyNoteAndOpensTheVideoPickerOnAPhone` (iPhone) | `PageVideoTest.aFrameTakesTheVideosShapeAndLength` | `PageVideo.test` `aFrameTakesTheVideosShape` |
| T2 play, pause, never by itself | | `VideoTests.testATapPlaysAndATapPauses` | `PageVideoTest.aTapPlaysAndATapPauses` | (device check), `CanvasInput.test` `aTapOnAVideoPlaysItAndATapOnPaperDoesNot` |
| T3 ink tied to the time | `objects::video` `ink_written_while_playing_takes_the_time_its_first_point_was_written`; `edit::objects` `ink_written_while_a_video_plays_is_tied_to_its_time` | (core; the apps report the player's time) | (core) | (core) |
| T4 preview, export | `edit::objects` `the_preview_shows_the_frame_with_its_length` | | | (core) |
| T5 screen readers | `objects::video` `lengths_read_like_a_player` | `VideoTests.testVoiceOverReadsTheLength` | `PageVideoTest.talkBackReadsTheLength` | `PageVideo.test` `readerReadsTheLength` |

Simulator and device checks still open (none booted for this change):
- iPad and iPhone: run `VideoTests`; More tools › Insert › Video picks an MP4 from Files; the frame shows the first
  image and its length; a tap plays it in place (it zooms and turns with the page), a tap pauses; write while it plays,
  pause, tap that ink: it plays from there; screenshot next to `Video on the page` and `Video playing, ink linked`;
  VoiceOver reads "Video, 12:14, …".
- Android tablet and phone: Insert › Video (and More tools); the same; TalkBack. The in-place player follows the
  frame on scroll and zoom (not yet on a turned frame).
- HarmonyOS (device): Insert › Video (from the gallery); the same; the screen reader.
- All: the test files of PAG-27's "Done when" (an MP4 from each platform's camera) play on the other two; the pen
  latency budget of PEN-01 while a video plays.
