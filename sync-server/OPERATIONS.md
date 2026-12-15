# Single-host sync operations

## Deployment

Use the same DNS name in Caddyfile and INKSTEAD_PUBLIC_URL (HTTPS). Point DNS at
Caddy, allow inbound TCP 80/443 and persist Caddy's certificate volume. Keep the
backend on loopback or the private Compose network. Preserve WebSocket upgrades
for /v1/sync. Restrict /metrics and /v1/admin/* at the proxy to the management
network before exposing it. The example proxies every route. Keep registration
invite-only and mount the admin token separately. Leave trust_forwarded_for off
unless only a trusted proxy can reach the backend and it replaces incoming
forwarding headers. Otherwise clients behind the proxy share its HTTP bucket
(200 burst, 50/s refill). Verify the certificate chain, HTTPS /healthz and a
device reconnect over WSS before admitting traffic.

## Offline copy

Use Linux with Python 3.11+ and the default data layout (inkstead.db and blobs/
under one directory). Check that database_url and blob_store are unset. For
Compose, run on the host against the mounted data volume as its service user.
Use private, existing output parents outside the source, with space for two
full copies. Keep configuration, credentials and client recovery keys separately.

1. Drain traffic, stop all writers including maintenance and admin commands,
   and confirm the service is down. Keep the entire SQLite directory together.
   The script cannot enforce downtime across the database and filesystem.
2. Run from sync-server, substituting the actual paths.

```sh
set -eu
umask 077
snapshot=$(./offline.py backup /srv/inkstead/data /srv/snapshots)
printf '%s\n' "$snapshot"
```

3. Restart the original service and check /healthz. Copy the completed directory
   to encrypted, access-controlled off-host storage. Protect the SHA-256 manifest
   independently against modification. Checksums detect accidental changes only.
   Use only trusted backups. Ignore .incomplete-* directories after interruptions.
4. Schedule nightly and before upgrades. Retain 7 daily and 4 weekly copies.
   Target at most 24 hours of lost writes. Time a full isolated restore monthly
   to set a recovery budget for the actual dataset.

The SQLite backup includes committed WAL data. Only database-referenced files
are copied, including .part prefixes. A length mismatch or missing file stops
the copy. Preserve the source, investigate storage errors and restart affected
uploads with PUT from byte zero before retrying. Never pad missing bytes.

## Recovery

1. Stop writes and keep the original directory untouched. Select a verified
   snapshot and use the matching server version. From the same shell run

```sh
restored=$(./offline.py restore "$snapshot" /srv/recovery)
printf '%s\n' "$restored"
```

2. On error, keep traffic closed and try the previous verified copy. Restore
   validates SQLite integrity, foreign keys, file lengths and hashes in a new
   private directory before publishing its path. Never overlay a running store.
3. Set INKSTEAD_DATA_DIR to the printed directory or mount it as /data.
   Check ownership and start one instance behind closed ingress. Check /healthz,
   usage counts and a known test device's signed catch-up and blob download.
   HTTP tokens expire on restart. Authenticate again. Restart once more and
   repeat before reopening traffic. If validation fails, stop and switch back
   to the preserved directory if healthy. Reconcile any divergent writes first.

## Monitoring and local drill

Probe /healthz every minute. Page after three failures, a failed backup or
restore, a snapshot older than 24 hours, or less than 15% free disk. Warn at
14 days to certificate expiry. Scrape /metrics privately. Investigate sustained
five-minute increases in inkstead_http_rate_limited_total, inkstead_auth_failures_total
or inkstead_messages_rejected_total. Check proxy addressing, registration and
quotas. Compare inkstead_connections_open and inkstead_messages_stored_total
with expected activity. Counters reset on restart.

Run `cargo test --locked --test operations -- --nocapture` locally. One WSL2
debug run with synthetic opaque bytes on loopback took 1.683 s for 64 sequential
signed 1 KiB updates through ACK (about 38/s including signing and a midway reader catch-up), then 32.9 ms
for reconnect and replay of the last 32 after restore and restart. Metrics
reported 65,536 message bytes, 8,292 upload bytes and zero rejected messages.
The drill checks corruption refusal, signatures and both 8 KiB downloads,
including an upload resumed from byte 100. One writer, one reader, one space,
no TLS or WAN. This sample establishes neither saturation nor a production SLA.
