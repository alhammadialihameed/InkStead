# inkstead-sync

The sync server for Inkstead. It stores and forwards end-to-end encrypted messages between your devices, so a stroke
written on one tablet shows up on the others within a second. It can't read anything: notes, names and settings are
encrypted on the devices before they leave them.

- Protocol: [docs/sync-protocol.md](../docs/sync-protocol.md) and [proto/sync.proto](../proto/sync.proto)
- Feature spec: [docs/spec/08-sync.md](../docs/spec/08-sync.md) (SYN-13, SYN-14, SYN-17, SYN-18)
- License: GNU Affero General Public License, version 3 or later. If you run a modified version for other people,
  you have to offer them its source.

One small binary (about 4 MB, a 6 MB Docker image, a few MB of memory when idle) with SQLite storage and blobs in a
folder. It needs no other services.

## Quick start on your own computer

For trying it out with the apps on the same machine (simulators and emulators included):

```sh
docker build -f sync-server/Dockerfile -t inkstead-sync .        # from the repository root
docker run --rm -p 8080:8080 -v inkstead_data:/data \
    -e INKSTEAD_REGISTRATION=open inkstead-sync
```

Or without Docker (Rust 1.89 or newer):

```sh
cd sync-server
INKSTEAD_REGISTRATION=open cargo run --release
```

The server listens on port 8080 and keeps its data in `./data` (`/data` in Docker). In the app, use
`http://localhost:8080` as server address on an iPad simulator, and `http://10.0.2.2:8080` on an Android emulator.
`registration=open` lets any device register; use it only on your own machine or network.

Check that it runs: `curl http://localhost:8080/v1/info`.

## Running it for real

You need a machine that your devices can reach (a Raspberry Pi 4 or 5, a NAS, a small VPS) and, if it is reachable
from the internet, a domain name pointing to it.

1. Copy `docker-compose.yml` and `Caddyfile` from this folder into a new folder on the server.
2. Replace `sync.example.com` with your domain in both files.
3. Create an admin token: `openssl rand -hex 32 > admin_token.txt`
4. Start: `docker compose up -d`. Caddy gets a Let's Encrypt certificate on its own (ports 80 and 443 must be open).
5. Create an invite for your first device:

   ```sh
   docker compose exec inkstead-sync /inkstead-sync admin invite --name "Your name"
   ```

   It prints a QR code and a link `inkstead://server?u=…&t=…`, valid for 24 hours and usable once. Scan the QR code
   in the app (Settings > Sync and devices > Own server), or paste the link where the app asks for a server address.
   Your other devices then join by pairing with the first one; they don't need an invite. Other people do.

Without a public address the server works just as well inside your home network or behind Tailscale or WireGuard.
Without TLS, apps only accept the server on a private address and show a warning.

**Updating:** `docker compose pull && docker compose up -d`. The database is migrated at startup, after an automatic
copy to `/data/backup/`.

**Backups:** `docker compose exec inkstead-sync /inkstead-sync admin backup /data/backup` writes a consistent copy
of the database and a list of blob files. Everything in it is encrypted, so you can store it anywhere. Losing the
server loses no notes: every device has the whole library and uploads it again to a new server.

### Without Docker

Build with `cargo build --release` and run `target/release/inkstead-sync` under systemd or similar, with a
configuration file (see below). Put a reverse proxy with TLS (Caddy, nginx) in front of it; WebSocket upgrades must
be passed through for `/v1/sync` and `/v1/pair/`.

## Configuration

Settings come from `inkstead-sync.toml` (in the working directory, or the file given with `--config` or
`INKSTEAD_CONFIG`) and from environment variables named `INKSTEAD_` plus the key in capitals. Environment variables
win. A commented example is in [inkstead-sync.example.toml](inkstead-sync.example.toml).

| Key | Default | Meaning |
|---|---|---|
| `public_url` | none | Address of the server as the apps see it; used in invite links. Set it for anything beyond localhost. |
| `listen` | `0.0.0.0:8080` | Listen address. |
| `data_dir` | `./data` (`/data` in Docker) | Database, blobs and backups. |
| `database_url` | `sqlite://<data_dir>/inkstead.db` | SQLite only for now. |
| `blob_store` | `file://<data_dir>/blobs` | A folder only for now. |
| `registration` | `invite` | Who may register a person: `invite`, `open` or `closed`. |
| `admin_token`, `admin_token_file` | none | Token for `/v1/admin`; without one the admin API is off. |
| `max_space_bytes` | `0` (no limit) | Quota per space. At 100 percent new files are refused; text and ink sync up to 110 percent. |
| `max_persons` | `0` (no limit) | Most persons the server accepts. |
| `max_blob_bytes` | 10 GiB | Largest single file. |
| `log_retention_days` | `30` | How long messages stay after a snapshot covers them. |
| `trust_forwarded_for` | `false` | Use `X-Forwarded-For` for the client address (only behind your own proxy). |
| `log` | `info` | Log level; `RUST_LOG` overrides it. |

Not supported yet: PostgreSQL, S3 blob storage, automatic certificates (`acme_domain`) and push notifications.

## Commands

```text
inkstead-sync [serve]                         run the server
inkstead-sync admin invite --name NAME [--hours N]
inkstead-sync admin backup DIR
inkstead-sync healthcheck                     exit 0 when /healthz answers (used by the Docker health check)
inkstead-sync version
```

## Monitoring

- `GET /healthz`: `200` when the database answers.
- `GET /metrics`: Prometheus counters (connections, messages, bytes, blobs). They contain no ids or names.
- `GET /v1/admin/usage` with the admin token: counts of persons, devices, spaces, messages and blobs.

Logs hold times, error codes and counts, never ids of people, spaces or documents.

## What the server knows

Device public keys, which devices belong together, how many spaces and (blinded) documents there are, message sizes
rounded by the apps, times and IP addresses. Not: note, folder, library, person or device names, or any content. See
SYN-28 in the spec.

## Development

```sh
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
```

The integration tests in `tests/` run fake devices against a real server on a random port: live forwarding,
catch-up after being offline, duplicates, bundles, ephemeral messages, signature checks, key rotation, revocation,
read-only members, snapshots and compaction, restarts, long polling, registration, blobs, recovery bundles and
pairing.

Code layout: `api/` (HTTP routes), `ws.rs` (live sync WebSocket), `poll.rs` (long polling), `session.rs` (logic shared
by both), `committer.rs` (group commit), `hub.rs` (routing between connections), `pair.rs` (pairing rendezvous),
`store/` (storage trait and SQLite), `jobs.rs` (compaction and cleanup). The protocol types come from the
`inkstead-sync-proto` crate in `../proto`.
