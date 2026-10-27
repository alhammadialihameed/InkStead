// SPDX-License-Identifier: GPL-3.0-or-later

//! Noise over TCP for LAN sync (docs/formats/lan-sync.md).
//!
//! Every Noise message travels as a 2-byte big-endian length and the
//! message. After the handshake an application message is a 4-byte
//! big-endian length and its bytes, cut into Noise transport messages of
//! at most 65,519 bytes of plaintext.

use snow::{HandshakeState, TransportState};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;
use tokio::net::tcp::{OwnedReadHalf, OwnedWriteHalf};
use tokio::sync::mpsc;

use crate::error::{Error, Result};

pub(crate) const SYNC_PATTERN: &str = "Noise_XX_25519_ChaChaPoly_BLAKE2s";
pub(crate) const PAIR_PATTERN: &str = "Noise_NNpsk0_25519_ChaChaPoly_BLAKE2s";
/// First byte a connecting device sends: library sync or pairing.
pub(crate) const KIND_SYNC: u8 = b'L';
pub(crate) const KIND_PAIR: u8 = b'P';

const NOISE_MAX: usize = 65535;
const TAG: usize = 16;
const CHUNK: usize = NOISE_MAX - TAG;
/// Largest application message accepted.
pub(crate) const MESSAGE_MAX: usize = 64 * 1024 * 1024;

fn lan_err(what: impl std::fmt::Display) -> Error {
    Error::Sync(format!("LAN: {what}"))
}

pub(crate) async fn write_frame(w: &mut (impl AsyncWriteExt + Unpin), bytes: &[u8]) -> Result<()> {
    let len = u16::try_from(bytes.len()).map_err(|_| lan_err("frame too large"))?;
    let mut buf = Vec::with_capacity(2 + bytes.len());
    buf.extend_from_slice(&len.to_be_bytes());
    buf.extend_from_slice(bytes);
    w.write_all(&buf).await.map_err(lan_err)
}

pub(crate) async fn read_frame(r: &mut (impl AsyncReadExt + Unpin)) -> Result<Vec<u8>> {
    let mut len = [0u8; 2];
    r.read_exact(&mut len).await.map_err(lan_err)?;
    let mut buf = vec![0u8; u16::from_be_bytes(len) as usize];
    r.read_exact(&mut buf).await.map_err(lan_err)?;
    Ok(buf)
}

/// Runs a handshake to the end over `stream`.
pub(crate) async fn handshake(
    stream: &mut TcpStream,
    mut hs: HandshakeState,
) -> Result<HandshakeState> {
    let mut buf = vec![0u8; NOISE_MAX];
    while !hs.is_handshake_finished() {
        if hs.is_my_turn() {
            let n = hs.write_message(&[], &mut buf).map_err(lan_err)?;
            write_frame(stream, &buf[..n]).await?;
        } else {
            let frame = read_frame(stream).await?;
            hs.read_message(&frame, &mut buf).map_err(lan_err)?;
        }
    }
    Ok(hs)
}

/// The two halves of an open Noise channel. Raw frames come in through a
/// reader task; [`Channel::open_frame`] turns them into messages.
pub(crate) struct Channel {
    transport: TransportState,
    writer: OwnedWriteHalf,
    inbox: Vec<u8>,
}

/// Starts reading frames off `reader` into a channel.
pub(crate) fn spawn_reader(mut reader: OwnedReadHalf) -> mpsc::Receiver<Vec<u8>> {
    // Room for a whole blob part (4 MiB) and more, so two devices sending
    // each other parts at once never wait on each other.
    let (tx, rx) = mpsc::channel(256);
    super::super::runtime().spawn(async move {
        while let Ok(frame) = read_frame(&mut reader).await {
            if tx.send(frame).await.is_err() {
                break;
            }
        }
    });
    rx
}

impl Channel {
    pub(crate) fn new(transport: TransportState, writer: OwnedWriteHalf) -> Self {
        Channel {
            transport,
            writer,
            inbox: Vec::new(),
        }
    }

    pub(crate) fn remote_static(&self) -> Option<Vec<u8>> {
        self.transport.get_remote_static().map(<[u8]>::to_vec)
    }

    /// Sends one application message.
    pub(crate) async fn send(&mut self, message: &[u8]) -> Result<()> {
        let mut plain = Vec::with_capacity(4 + message.len());
        plain.extend_from_slice(&(message.len() as u32).to_be_bytes());
        plain.extend_from_slice(message);
        let mut buf = vec![0u8; NOISE_MAX];
        for chunk in plain.chunks(CHUNK) {
            let n = self
                .transport
                .write_message(chunk, &mut buf)
                .map_err(lan_err)?;
            write_frame(&mut self.writer, &buf[..n]).await?;
        }
        Ok(())
    }

    /// Decrypts a frame; returns the messages it completed.
    pub(crate) fn open_frame(&mut self, frame: &[u8]) -> Result<Vec<Vec<u8>>> {
        let mut buf = vec![0u8; NOISE_MAX];
        let n = self
            .transport
            .read_message(frame, &mut buf)
            .map_err(lan_err)?;
        self.inbox.extend_from_slice(&buf[..n]);
        let mut out = Vec::new();
        loop {
            if self.inbox.len() < 4 {
                break;
            }
            let len =
                u32::from_be_bytes([self.inbox[0], self.inbox[1], self.inbox[2], self.inbox[3]])
                    as usize;
            if len > MESSAGE_MAX {
                return Err(lan_err("message too large"));
            }
            if self.inbox.len() < 4 + len {
                break;
            }
            out.push(self.inbox[4..4 + len].to_vec());
            self.inbox.drain(..4 + len);
        }
        Ok(out)
    }
}

/// Waits for the next whole message on a channel.
pub(crate) async fn next_message(
    chan: &mut Channel,
    frames: &mut mpsc::Receiver<Vec<u8>>,
    pending: &mut std::collections::VecDeque<Vec<u8>>,
) -> Result<Vec<u8>> {
    loop {
        if let Some(m) = pending.pop_front() {
            return Ok(m);
        }
        let frame = frames
            .recv()
            .await
            .ok_or_else(|| lan_err("the connection closed"))?;
        pending.extend(chan.open_frame(&frame)?);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn noise_channel_round_trip() {
        let rt = super::super::super::runtime();
        rt.block_on(async {
            let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
            let addr = listener.local_addr().unwrap();
            let a_key = snow::Builder::new(SYNC_PATTERN.parse().unwrap())
                .generate_keypair()
                .unwrap();
            let b_key = snow::Builder::new(SYNC_PATTERN.parse().unwrap())
                .generate_keypair()
                .unwrap();
            let b_public = b_key.public.clone();
            let server = tokio::spawn(async move {
                let (mut s, _) = listener.accept().await.unwrap();
                let hs = snow::Builder::new(SYNC_PATTERN.parse().unwrap())
                    .local_private_key(&b_key.private)
                    .unwrap()
                    .prologue(b"test")
                    .unwrap()
                    .build_responder()
                    .unwrap();
                let hs = handshake(&mut s, hs).await.unwrap();
                let (r, w) = s.into_split();
                let mut chan = Channel::new(hs.into_transport_mode().unwrap(), w);
                let mut frames = spawn_reader(r);
                let mut pending = Default::default();
                let msg = next_message(&mut chan, &mut frames, &mut pending)
                    .await
                    .unwrap();
                chan.send(&msg).await.unwrap();
                msg.len()
            });
            let mut s = TcpStream::connect(addr).await.unwrap();
            let hs = snow::Builder::new(SYNC_PATTERN.parse().unwrap())
                .local_private_key(&a_key.private)
                .unwrap()
                .prologue(b"test")
                .unwrap()
                .build_initiator()
                .unwrap();
            let hs = handshake(&mut s, hs).await.unwrap();
            assert_eq!(hs.get_remote_static().unwrap(), b_public.as_slice());
            let (r, w) = s.into_split();
            let mut chan = Channel::new(hs.into_transport_mode().unwrap(), w);
            let mut frames = spawn_reader(r);
            let big: Vec<u8> = (0..200_000u32).map(|i| (i % 251) as u8).collect();
            chan.send(&big).await.unwrap();
            let mut pending = Default::default();
            let back = next_message(&mut chan, &mut frames, &mut pending)
                .await
                .unwrap();
            assert_eq!(back, big);
            assert_eq!(server.await.unwrap(), big.len());
        });
    }
}
