// SPDX-License-Identifier: GPL-3.0-or-later
//
// A small C layer over whisper.cpp for the core's `whisper` feature, so
// the Rust side never depends on the layout of `whisper_full_params`
// (which changes between whisper.cpp versions). Built by build.rs against
// the headers of the whisper.cpp that scripts/build-whisper.sh builds.

#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

#include "whisper.h"

void *ink_whisper_open(const char *model_path, int use_gpu) {
    struct whisper_context_params cp = whisper_context_default_params();
    cp.use_gpu = use_gpu != 0;
    return whisper_init_from_file_with_params(model_path, cp);
}

void ink_whisper_close(void *ctx) {
    if (ctx != NULL) {
        whisper_free((struct whisper_context *)ctx);
    }
}

const char *ink_whisper_version(void) {
    return whisper_version();
}

// Transcribes `n` samples (16 kHz mono, -1 to 1). `lang` is a Whisper
// language code or "auto"; `prompt` may be empty. Returns 0 on success.
int ink_whisper_run(void *ctx, const float *samples, int n, const char *lang,
                    const char *prompt, int translate, int threads) {
    struct whisper_full_params p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    p.n_threads = threads > 0 ? threads : 1;
    p.translate = translate != 0;
    // Each piece stands on its own: the core cuts at pauses and passes
    // the note's words as the prompt.
    p.no_context = true;
    p.single_segment = false;
    p.print_special = false;
    p.print_progress = false;
    p.print_realtime = false;
    p.print_timestamps = false;
    p.token_timestamps = true;
    p.suppress_nst = true;
    p.language = (lang != NULL && lang[0] != '\0') ? lang : "auto";
    // true would only detect the language and transcribe nothing.
    p.detect_language = false;
    p.initial_prompt = (prompt != NULL && prompt[0] != '\0') ? prompt : NULL;
    return whisper_full((struct whisper_context *)ctx, p, samples, n);
}

int ink_whisper_segments(void *ctx) {
    return whisper_full_n_segments((struct whisper_context *)ctx);
}

// Segment times in milliseconds.
int64_t ink_whisper_segment_t0(void *ctx, int i) {
    return whisper_full_get_segment_t0((struct whisper_context *)ctx, i) * 10;
}

int64_t ink_whisper_segment_t1(void *ctx, int i) {
    return whisper_full_get_segment_t1((struct whisper_context *)ctx, i) * 10;
}

float ink_whisper_segment_no_speech(void *ctx, int i) {
    return whisper_full_get_segment_no_speech_prob((struct whisper_context *)ctx, i);
}

int ink_whisper_tokens(void *ctx, int i) {
    return whisper_full_n_tokens((struct whisper_context *)ctx, i);
}

// A token of segment `i`: its text, times in milliseconds, probability and
// log probability. Returns 1 for a special token (timestamps, end of
// text), which the core leaves out.
int ink_whisper_token(void *ctx, int i, int j, const char **text, int64_t *t0,
                      int64_t *t1, float *p, float *plog) {
    struct whisper_context *c = (struct whisper_context *)ctx;
    whisper_token_data d = whisper_full_get_token_data(c, i, j);
    *text = whisper_full_get_token_text(c, i, j);
    *t0 = d.t0 * 10;
    *t1 = d.t1 * 10;
    *p = d.p;
    *plog = d.plog;
    return d.id >= whisper_token_eot(c) ? 1 : 0;
}

// The language detected for the last run, like "nl".
const char *ink_whisper_language(void *ctx) {
    int id = whisper_full_lang_id((struct whisper_context *)ctx);
    return id >= 0 ? whisper_lang_str(id) : "";
}
