# Model list tools

The apps download speech, language, embedding, speaker and math models from one signed list,
`manifest.json` with `manifest.json.sig` (see `docs/formats/transcript-format.md`). The core only
accepts a list signed with the key it was built with (`INKSTEAD_MODEL_MANIFEST_KEY`); a build
without a key downloads no models.

## The math model

`pack-math-model.sh` builds `pix2text-mfr-1.5.zip` (the encoder, decoder and tokenizer of
pix2text-mfr 1.5, MIT) and prints its entry for the list, `"kind": "math"`. The choice is
written down in `docs/spec/05-audio-and-recognition.md` (AUD-18, "Math model").

## Signing a list

```bash
INKSTEAD_MODEL_MANIFEST_SEED=<64 hex digits> cargo run -p inkstead-core --example sign_model_manifest -- manifest.json
```

This writes `manifest.json.sig` and prints the public key to build the core with. The project's
own seed and the published list are the owner's.

## A test list

To try model downloads before the real list exists, sign a list of your own with the test seed
below, serve it with the zip, and build the core with the printed test key. Never ship a build
with the test key.

- Test seed: `0707070707070707070707070707070707070707070707070707070707070707`
- `test-manifest.json` is a list with the math model only, with the size and SHA-256 that
  `pack-math-model.sh` gives. Put the zip next to it, sign it with the test seed, serve the folder
  (for example `python3 -m http.server 8000`) and point the app's managed model address at
  `http://localhost:8000`.
