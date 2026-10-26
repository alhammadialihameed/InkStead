// SPDX-License-Identifier: AGPL-3.0-or-later

//! The `inkstead-sync` command.

use std::path::PathBuf;
use std::process::ExitCode;

use inkstead_sync::config::Config;
use inkstead_sync::{Server, admin, build_state};

const USAGE: &str = "\
inkstead-sync, the Inkstead sync server

Usage:
  inkstead-sync [serve] [--config FILE]
  inkstead-sync admin invite --name NAME [--hours N] [--config FILE]
  inkstead-sync admin backup DIR [--config FILE]
  inkstead-sync healthcheck [--config FILE]
  inkstead-sync version

Configuration comes from inkstead-sync.toml (or --config, or INKSTEAD_CONFIG)
and INKSTEAD_* environment variables. See sync-server/README.md.
";

struct Args {
    words: Vec<String>,
    config: Option<PathBuf>,
    name: Option<String>,
    hours: Option<u32>,
}

fn parse_args() -> Result<Args, String> {
    let mut args = Args {
        words: Vec::new(),
        config: None,
        name: None,
        hours: None,
    };
    let mut it = std::env::args().skip(1);
    while let Some(arg) = it.next() {
        match arg.as_str() {
            "--config" => args.config = Some(it.next().ok_or("--config needs a file")?.into()),
            "--name" => args.name = Some(it.next().ok_or("--name needs a value")?),
            "--hours" => {
                let value = it.next().ok_or("--hours needs a number")?;
                args.hours = Some(value.parse().map_err(|_| "--hours needs a number")?);
            }
            "-h" | "--help" => args.words = vec!["help".into()],
            other if other.starts_with('-') => return Err(format!("unknown option {other}")),
            other => args.words.push(other.to_string()),
        }
    }
    Ok(args)
}

fn main() -> ExitCode {
    let args = match parse_args() {
        Ok(args) => args,
        Err(err) => {
            eprintln!("{err}\n\n{USAGE}");
            return ExitCode::from(2);
        }
    };
    let words: Vec<&str> = args.words.iter().map(String::as_str).collect();
    if matches!(words.as_slice(), ["help"]) {
        print!("{USAGE}");
        return ExitCode::SUCCESS;
    }
    if matches!(words.as_slice(), ["version"]) {
        println!("inkstead-sync {}", env!("CARGO_PKG_VERSION"));
        return ExitCode::SUCCESS;
    }
    let cfg = match Config::load(args.config.as_deref()) {
        Ok(cfg) => cfg,
        Err(err) => {
            eprintln!("configuration: {err}");
            return ExitCode::from(2);
        }
    };
    let filter = tracing_subscriber::EnvFilter::try_from_env("RUST_LOG")
        .or_else(|_| tracing_subscriber::EnvFilter::try_new(&cfg.log))
        .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("info"));
    tracing_subscriber::fmt()
        .with_env_filter(filter)
        .with_target(false)
        .with_ansi(std::io::IsTerminal::is_terminal(&std::io::stdout()))
        .init();
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()
        .expect("tokio runtime");
    let result = runtime.block_on(async move {
        match words.as_slice() {
            [] | ["serve"] => serve(cfg).await,
            ["admin", "invite"] => {
                let name = args.name.ok_or("admin invite needs --name")?;
                invite(cfg, &name, args.hours.unwrap_or(24)).await
            }
            ["admin", "backup", dir] => backup(cfg, PathBuf::from(dir)).await,
            ["healthcheck"] => healthcheck(&cfg).await,
            _ => Err(format!("unknown command\n\n{USAGE}")),
        }
    });
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("{err}");
            ExitCode::FAILURE
        }
    }
}

async fn serve(cfg: Config) -> Result<(), String> {
    if cfg.acme_domain.is_some() {
        tracing::warn!(
            "acme_domain is not supported yet; put a reverse proxy such as Caddy in front"
        );
    }
    if cfg.public_url.is_none() {
        tracing::warn!("public_url is not set; invite links will point to localhost");
    }
    let listener = tokio::net::TcpListener::bind(&cfg.listen)
        .await
        .map_err(|e| format!("cannot listen on {}: {e}", cfg.listen))?;
    let registration = cfg.registration.as_str();
    let server = Server::start(cfg, listener).await?;
    tracing::info!(
        "inkstead-sync {} listening on {} (registration: {registration})",
        env!("CARGO_PKG_VERSION"),
        server.addr
    );
    shutdown_signal().await;
    tracing::info!("shutting down");
    server.stop().await;
    Ok(())
}

async fn shutdown_signal() {
    #[cfg(unix)]
    {
        let mut term = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())
            .expect("signal handler");
        tokio::select! {
            _ = tokio::signal::ctrl_c() => {}
            _ = term.recv() => {}
        }
    }
    #[cfg(not(unix))]
    {
        let _ = tokio::signal::ctrl_c().await;
    }
}

async fn invite(cfg: Config, name: &str, hours: u32) -> Result<(), String> {
    let state = build_state(cfg).await?;
    let invite = admin::create_invite(state.store.as_ref(), &state.public_url, name, hours)
        .await
        .map_err(|e| e.to_string())?;
    if let Some(qr) = admin::qr_text(&invite.link) {
        println!("{qr}");
    }
    println!("Invite for {name}, valid {hours} hours, single use:");
    println!("{}", invite.link);
    Ok(())
}

async fn backup(cfg: Config, dir: PathBuf) -> Result<(), String> {
    let state = build_state(cfg).await?;
    let file = admin::backup(state.store.as_ref(), &state.blob_dir, &dir).await?;
    println!("database copied to {}", file.display());
    Ok(())
}

/// For container health checks: GET /healthz on the listen port.
async fn healthcheck(cfg: &Config) -> Result<(), String> {
    use tokio::io::{AsyncReadExt as _, AsyncWriteExt as _};
    let port = cfg.listen.rsplit(':').next().unwrap_or("8080");
    let mut stream = tokio::net::TcpStream::connect(format!("127.0.0.1:{port}"))
        .await
        .map_err(|e| format!("connect: {e}"))?;
    stream
        .write_all(b"GET /healthz HTTP/1.0\r\nHost: localhost\r\n\r\n")
        .await
        .map_err(|e| e.to_string())?;
    let mut response = Vec::new();
    let _ = tokio::time::timeout(
        std::time::Duration::from_secs(5),
        stream.read_to_end(&mut response),
    )
    .await;
    let text = String::from_utf8_lossy(&response);
    if text.starts_with("HTTP/1.0 200") || text.starts_with("HTTP/1.1 200") {
        Ok(())
    } else {
        Err(format!(
            "unhealthy: {}",
            text.lines().next().unwrap_or("no answer")
        ))
    }
}
