// SPDX-License-Identifier: GPL-3.0-or-later
//
// A test library for the release check in README.md: it writes one log line when it is loaded, and does nothing else.
// It is not PDFium. It must never be part of a target or a product.

#include <os/log.h>

__attribute__((constructor)) static void loaded(void) {
    os_log(OS_LOG_DEFAULT, "inkstead-pdfium-load-check: loaded");
}
