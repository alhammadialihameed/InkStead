// SPDX-License-Identifier: GPL-3.0-or-later
//
// A small C layer over llama.cpp for the core's `llama` feature, so the
// Rust side never depends on the layout of `llama_context_params` or
// `llama_batch` (which change between llama.cpp versions). Built by
// build.rs against the headers of the llama.cpp that scripts/build-llama.sh
// builds.

#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "llama.h"

static void quiet(enum ggml_log_level level, const char *text, void *user) {
    (void)level;
    (void)text;
    (void)user;
}

// Once per process. llama.cpp's own log goes nowhere: it would end up in
// the app's console with note text in it.
void ink_llama_init(void) {
    static int done = 0;
    if (!done) {
        done = 1;
        llama_log_set(quiet, NULL);
        llama_backend_init();
    }
}

void *ink_llama_load(const char *path, int gpu_layers) {
    struct llama_model_params p = llama_model_default_params();
    p.n_gpu_layers = gpu_layers;
    return llama_model_load_from_file(path, p);
}

void ink_llama_free_model(void *model) {
    if (model != NULL) {
        llama_model_free((struct llama_model *)model);
    }
}

// A context for answers (`embeddings` 0) or for vectors (1). For vectors
// a whole passage goes in one batch, as encoder models need.
void *ink_llama_context(void *model, uint32_t n_ctx, int threads, int embeddings) {
    struct llama_context_params p = llama_context_default_params();
    p.n_ctx = n_ctx;
    p.n_threads = threads;
    p.n_threads_batch = threads;
    p.no_perf = true;
    if (embeddings) {
        p.embeddings = true;
        p.n_batch = n_ctx;
        p.n_ubatch = n_ctx;
    }
    return llama_init_from_model((struct llama_model *)model, p);
}

void ink_llama_free_context(void *ctx) {
    if (ctx != NULL) {
        llama_free((struct llama_context *)ctx);
    }
}

int32_t ink_llama_ctx_train(void *model) {
    return llama_model_n_ctx_train((struct llama_model *)model);
}

int32_t ink_llama_n_ctx(void *ctx) {
    return (int32_t)llama_n_ctx((struct llama_context *)ctx);
}

int32_t ink_llama_dims(void *model) {
    return llama_model_n_embd_out((struct llama_model *)model);
}

// The messages in the model's chat template (ChatML when it has none or
// one llama.cpp does not know). Returns the length the prompt needs; it is
// written to `buf` only when that fits in `len`.
int32_t ink_llama_format(void *model, const char **roles, const char **contents, size_t n,
                         char *buf, int32_t len) {
    struct llama_chat_message *chat = malloc(sizeof(struct llama_chat_message) * (n > 0 ? n : 1));
    if (chat == NULL) {
        return -1;
    }
    for (size_t i = 0; i < n; i++) {
        chat[i].role = roles[i];
        chat[i].content = contents[i];
    }
    const char *tmpl = llama_model_chat_template((struct llama_model *)model, NULL);
    int32_t r = -1;
    if (tmpl != NULL) {
        r = llama_chat_apply_template(tmpl, chat, n, true, buf, len);
    }
    if (r < 0) {
        r = llama_chat_apply_template("chatml", chat, n, true, buf, len);
    }
    free(chat);
    return r;
}

static llama_token *tokenize(const struct llama_vocab *vocab, const char *text, bool special,
                             int32_t *count) {
    int32_t len = (int32_t)strlen(text);
    int32_t n = -llama_tokenize(vocab, text, len, NULL, 0, true, special);
    if (n <= 0) {
        *count = 0;
        return NULL;
    }
    llama_token *tokens = malloc(sizeof(llama_token) * (size_t)n);
    if (tokens == NULL) {
        return NULL;
    }
    *count = llama_tokenize(vocab, text, len, tokens, n, true, special);
    if (*count < 0) {
        free(tokens);
        return NULL;
    }
    return tokens;
}

static void clear(struct llama_context *ctx) {
    llama_memory_t mem = llama_get_memory(ctx);
    if (mem != NULL) {
        llama_memory_clear(mem, true);
    }
}

// Called with each piece of the answer; a non-zero return stops.
typedef int (*ink_llama_piece)(void *user, const char *piece, int32_t len);

// Answers `prompt` (already in the chat template). Returns 0 when the
// model ended the answer, 1 when `on_piece` stopped it, 2 at `max_tokens`
// or the end of the context, -1 when the prompt could not be read, -2 when
// it does not fit in the context, -3 when llama.cpp failed.
int32_t ink_llama_generate(void *ctxp, const char *prompt, float temp, uint32_t seed,
                           int32_t max_tokens, ink_llama_piece on_piece, void *user,
                           int32_t *n_in, int32_t *n_out) {
    struct llama_context *ctx = (struct llama_context *)ctxp;
    const struct llama_vocab *vocab = llama_model_get_vocab(llama_get_model(ctx));
    *n_in = 0;
    *n_out = 0;
    clear(ctx);
    int32_t n = 0;
    llama_token *tokens = tokenize(vocab, prompt, true, &n);
    if (tokens == NULL) {
        return -1;
    }
    int32_t n_ctx = (int32_t)llama_n_ctx(ctx);
    if (n >= n_ctx - 8) {
        free(tokens);
        return -2;
    }
    if (max_tokens <= 0 || n + max_tokens > n_ctx) {
        max_tokens = n_ctx - n;
    }
    *n_in = n;
    int32_t step = (int32_t)llama_n_batch(ctx);
    for (int32_t i = 0; i < n; i += step) {
        int32_t k = n - i < step ? n - i : step;
        if (llama_decode(ctx, llama_batch_get_one(tokens + i, k)) != 0) {
            free(tokens);
            return -3;
        }
    }
    free(tokens);

    struct llama_sampler *smpl = llama_sampler_chain_init(llama_sampler_chain_default_params());
    if (temp <= 0.0f) {
        llama_sampler_chain_add(smpl, llama_sampler_init_greedy());
    } else {
        llama_sampler_chain_add(smpl, llama_sampler_init_top_k(40));
        llama_sampler_chain_add(smpl, llama_sampler_init_top_p(0.95f, 1));
        llama_sampler_chain_add(smpl, llama_sampler_init_min_p(0.05f, 1));
        llama_sampler_chain_add(smpl, llama_sampler_init_temp(temp));
        llama_sampler_chain_add(smpl, llama_sampler_init_dist(seed));
    }
    int32_t result = 2;
    char piece[256];
    for (int32_t i = 0; i < max_tokens; i++) {
        llama_token tok = llama_sampler_sample(smpl, ctx, -1);
        if (llama_vocab_is_eog(vocab, tok)) {
            result = 0;
            break;
        }
        int32_t len = llama_token_to_piece(vocab, tok, piece, (int32_t)sizeof(piece), 0, false);
        *n_out += 1;
        if (len > 0 && on_piece(user, piece, len) != 0) {
            result = 1;
            break;
        }
        if (llama_decode(ctx, llama_batch_get_one(&tok, 1)) != 0) {
            result = -3;
            break;
        }
    }
    llama_sampler_free(smpl);
    return result;
}

// The vector of `text` in `out` (`dims` floats, not normalized). Returns
// the number written, -1 when the text could not be read, -3 when
// llama.cpp failed. A text longer than the context is cut.
int32_t ink_llama_embed(void *ctxp, const char *text, float *out, int32_t dims) {
    struct llama_context *ctx = (struct llama_context *)ctxp;
    const struct llama_model *model = llama_get_model(ctx);
    const struct llama_vocab *vocab = llama_model_get_vocab(model);
    clear(ctx);
    int32_t n = 0;
    llama_token *tokens = tokenize(vocab, text, false, &n);
    if (tokens == NULL || n == 0) {
        free(tokens);
        return -1;
    }
    int32_t limit = (int32_t)llama_n_batch(ctx);
    if (n > limit) {
        n = limit;
    }
    struct llama_batch batch = llama_batch_init(n, 0, 1);
    for (int32_t i = 0; i < n; i++) {
        batch.token[i] = tokens[i];
        batch.pos[i] = i;
        batch.n_seq_id[i] = 1;
        batch.seq_id[i][0] = 0;
        batch.logits[i] = 1;
    }
    batch.n_tokens = n;
    free(tokens);
    int32_t status;
    if (llama_model_has_encoder(model) && !llama_model_has_decoder(model)) {
        status = llama_encode(ctx, batch);
    } else {
        status = llama_decode(ctx, batch);
    }
    llama_batch_free(batch);
    if (status != 0) {
        return -3;
    }
    const float *v = llama_get_embeddings_seq(ctx, 0);
    if (v == NULL) {
        v = llama_get_embeddings_ith(ctx, n - 1);
    }
    if (v == NULL) {
        return -3;
    }
    int32_t have = llama_model_n_embd_out(model);
    if (have > dims) {
        have = dims;
    }
    memcpy(out, v, sizeof(float) * (size_t)have);
    return have;
}
