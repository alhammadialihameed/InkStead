# Security policy

**Report suspected vulnerabilities privately to [support@inkstead.org](mailto:support@inkstead.org?subject=Inkstead%20security%20report)** with the subject “Inkstead security report”. If you are unsure whether a bug could expose data, contact us privately first.

## What to report

Use email for issues such as unauthorized access to a locked note, exposure of sync keys or a backup that reveals protected content. Keep details out of public issues, pull requests and Discord.

For ordinary bugs without a security impact, such as a misplaced toolbar, use the [issue tracker](https://github.com/alhammadialihameed/InkStead/issues/new/choose).

## Versions and components

The current app version is 0.1.0 (pre-release). Security fixes are developed on `main`.

| Component | What to include |
| --- | --- |
| iOS, iPadOS and Android apps | App version, build number if available, and OS version |
| Shared Rust core and sync protocol | Commit or version and the affected operation |
| Self-hosted sync server | Server version or commit and relevant deployment settings with sensitive values removed |

Reports about older builds are welcome. Include the exact build you tested. There is no separate maintenance schedule for earlier pre-release builds. HarmonyOS NEXT development is paused.

## What to include

1. Describe what happened, who could be affected and what access was required.
2. Identify the affected component and version using the table above.
3. Give the shortest steps you can reproduce with fictional data on a system you control. Describe the expected and actual results.

Never send passwords, tokens, private keys, recovery or pairing codes, real notes, complete backups or raw logs. If a sensitive file seems necessary, ask for a secure transfer method first.

## Coordinating disclosure

Keep reproduction details private while the maintainer investigates. Use the same email thread for follow-up questions and to coordinate publication of the findings and any fix.
