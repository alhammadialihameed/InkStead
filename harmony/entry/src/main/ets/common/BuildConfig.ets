// SPDX-License-Identifier: GPL-3.0-or-later

// Values set per build. The OAuth client ids for sync through your own cloud (SYN-29) are not
// in the repository: fill them in here for a release build (see harmony/README.md). While one
// is empty, Sync and devices shows that provider as "Not configured in this build".

export class BuildConfig {
  /** Google Cloud OAuth client id for Google Drive (appDataFolder). */
  static readonly GOOGLE_DRIVE_CLIENT_ID: string = '';
  /** Dropbox app key of an app with the "App folder" access type. */
  static readonly DROPBOX_CLIENT_ID: string = '';
  /** Microsoft Entra application (client) id for OneDrive (the app folder). */
  static readonly ONEDRIVE_CLIENT_ID: string = '';
  /**
   * Microsoft Entra application (client) id for importing OneNote through a Microsoft account
   * (ORG-19): a public client with the delegated permission Notes.Read and the redirect
   * org.inkstead.app:/onenote. Empty uses the OneDrive id; both empty dims "Sign in with Microsoft".
   */
  static readonly ONENOTE_CLIENT_ID: string = '';
  /**
   * Where the provider sends the browser after sign-in. module.json5 routes the scheme to
   * EntryAbility; register the same URI with every provider.
   */
  static readonly OAUTH_REDIRECT_URI: string = 'org.inkstead.app:/oauth';
}
