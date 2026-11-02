// SPDX-License-Identifier: GPL-3.0-or-later
//
// Included into every C file of the llama.cpp and whisper.cpp builds for
// HarmonyOS (scripts/build-llama.sh, scripts/build-whisper.sh). Its musl has
// sched_setaffinity but no pthread_setaffinity_np, which ggml calls on
// Linux; on Android ggml uses sched_setaffinity(0, ...) for the calling
// thread, and this does the same.
#ifndef INKSTEAD_OHOS_COMPAT_H
#define INKSTEAD_OHOS_COMPAT_H

#include <pthread.h>
#include <sched.h>

static inline int pthread_setaffinity_np(pthread_t thread, size_t size, const cpu_set_t *set) {
    (void)thread;
    return sched_setaffinity(0, size, set);
}

#endif
