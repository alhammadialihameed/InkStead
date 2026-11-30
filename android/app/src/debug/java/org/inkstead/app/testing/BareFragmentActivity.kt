// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.testing

import androidx.fragment.app.FragmentActivity

/**
 * An empty FragmentActivity for tests, in debug builds only. The ePub reader's navigator (Readium) is a fragment, so
 * it doesn't run in the ComponentActivity other UI tests use.
 */
class BareFragmentActivity : FragmentActivity()
