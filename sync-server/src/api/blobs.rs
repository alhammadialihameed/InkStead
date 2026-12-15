// SPDX-License-Identifier: AGPL-3.0-or-later

//! Blob upload (resumable), download (with `Range`) and cleanup marks (SYN-18).

use std::io::SeekFrom;

use axum::Json;
use axum::body::Body;
use axum::extract::{Path, State};
use axum::http::{HeaderMap, HeaderName, HeaderValue, StatusCode, header};
use axum::response::{IntoResponse, Response};
use futures_util::StreamExt as _;
use serde::Deserialize;
use tokio::io::{AsyncSeekExt as _, AsyncWriteExt as _};

use super::{AppRef, decode};
use crate::blobs::{blob_path, part_path};
use crate::metrics::Metrics;
use crate::state::{ApiError, AppState};
use crate::store::BlobRow;
use crate::util::now_ms;

const UPLOAD_LENGTH: HeaderName = HeaderName::from_static("upload-length");
const UPLOAD_OFFSET: HeaderName = HeaderName::from_static("upload-offset");
const UPLOAD_COMPLETE: HeaderName = HeaderName::from_static("upload-complete");

struct Ids {
    space: Vec<u8>,
    blob: Vec<u8>,
}

async fn ids(
    state: &AppState,
    headers: &HeaderMap,
    sid: &str,
    bid: &str,
    write: bool,
) -> Result<Ids, ApiError> {
    let token = state.authenticate_device(headers)?;
    let space = decode(sid, 16, "space id")?;
    let blob = decode(bid, 32, "blob id")?;
    if write {
        state.require_writer(&space, &token.person).await?;
    } else {
        state.role(&space, &token.person).await?;
    }
    Ok(Ids { space, blob })
}

fn header_u64(headers: &HeaderMap, name: &HeaderName) -> Result<Option<u64>, ApiError> {
    match headers.get(name) {
        None => Ok(None),
        Some(v) => v
            .to_str()
            .ok()
            .and_then(|s| s.trim().parse().ok())
            .map(Some)
            .ok_or_else(|| ApiError::bad_request(format!("invalid {name} header"))),
    }
}

fn upload_headers(row: &BlobRow) -> [(HeaderName, HeaderValue); 3] {
    [
        (UPLOAD_LENGTH, HeaderValue::from(row.size)),
        (UPLOAD_OFFSET, HeaderValue::from(row.offset)),
        (
            UPLOAD_COMPLETE,
            HeaderValue::from_static(if row.complete { "?1" } else { "?0" }),
        ),
    ]
}

/// Marks a blob busy for the duration of an upload request.
struct Busy<'a> {
    state: &'a AppState,
    key: (Vec<u8>, Vec<u8>),
}

impl<'a> Busy<'a> {
    fn take(state: &'a AppState, ids: &Ids) -> Result<Busy<'a>, ApiError> {
        let key = (ids.space.clone(), ids.blob.clone());
        if !state
            .blob_busy
            .lock()
            .expect("blob lock")
            .insert(key.clone())
        {
            return Err(ApiError::conflict("another upload of this blob is running"));
        }
        Ok(Busy { state, key })
    }
}

impl Drop for Busy<'_> {
    fn drop(&mut self) {
        self.state
            .blob_busy
            .lock()
            .expect("blob lock")
            .remove(&self.key);
    }
}

/// Appends the request body to the part file from `offset`, then records
/// progress (also when the body breaks off, so the upload can resume).
async fn receive(
    state: &AppState,
    ids: &Ids,
    size: u64,
    offset: u64,
    body: Body,
) -> Result<BlobRow, ApiError> {
    let part = part_path(&state.blob_dir, &ids.space, &ids.blob);
    if let Some(parent) = part.parent() {
        tokio::fs::create_dir_all(parent).await.map_err(io_error)?;
    }
    let mut file = tokio::fs::OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(&part)
        .await
        .map_err(io_error)?;
    // Extending a lost or truncated part would silently replace ciphertext with zeros.
    if file.metadata().await.map_err(io_error)?.len() < offset {
        return Err(ApiError::conflict(
            "upload prefix missing; restart with PUT",
        ));
    }
    file.set_len(offset).await.map_err(io_error)?;
    file.seek(SeekFrom::Start(offset)).await.map_err(io_error)?;
    let mut written = offset;
    let mut too_long = false;
    let mut stream = body.into_data_stream();
    while let Some(chunk) = stream.next().await {
        let Ok(chunk) = chunk else {
            break;
        };
        if written + chunk.len() as u64 > size {
            too_long = true;
            break;
        }
        if let Err(err) = file.write_all(&chunk).await {
            tracing::warn!("blob write failed: {err}");
            break;
        }
        written += chunk.len() as u64;
        Metrics::add(&state.metrics.blob_bytes_uploaded_total, chunk.len() as u64);
    }
    file.flush().await.map_err(io_error)?;
    file.sync_data().await.map_err(io_error)?;
    drop(file);
    let complete = written == size;
    if complete {
        tokio::fs::rename(&part, blob_path(&state.blob_dir, &ids.space, &ids.blob))
            .await
            .map_err(io_error)?;
    }
    state
        .store
        .blob_progress(&ids.space, &ids.blob, written, complete, now_ms())
        .await?;
    if too_long {
        return Err(ApiError::bad_request("body goes past Upload-Length"));
    }
    Ok(BlobRow {
        size,
        offset: written,
        complete,
        updated_at: now_ms(),
    })
}

fn io_error(err: std::io::Error) -> ApiError {
    if err.raw_os_error() == Some(28) {
        return ApiError::quota("the server's disk is full");
    }
    tracing::error!("blob storage: {err}");
    ApiError::unavailable("blob storage failed")
}

fn upload_response(status: StatusCode, row: &BlobRow) -> Response {
    (status, upload_headers(row)).into_response()
}

pub async fn put(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, bid)): Path<(String, String)>,
    body: Body,
) -> Result<Response, ApiError> {
    let ids = ids(&state, &headers, &sid, &bid, true).await?;
    let size = header_u64(&headers, &UPLOAD_LENGTH)?
        .ok_or_else(|| ApiError::bad_request("Upload-Length is required"))?;
    if size > state.cfg.max_blob_bytes {
        return Err(ApiError::too_large("blob is larger than max_blob_bytes"));
    }
    if let Some(row) = state.store.blob(&ids.space, &ids.blob).await?
        && row.complete
    {
        state
            .store
            .blob_mark_live(&ids.space, vec![ids.blob.clone()], now_ms())
            .await?;
        return Ok(upload_response(StatusCode::OK, &row));
    }
    if state.cfg.max_space_bytes > 0 {
        let space = state
            .store
            .space(&ids.space)
            .await?
            .ok_or_else(|| ApiError::not_found("unknown space"))?;
        if space.bytes_used + size > state.cfg.max_space_bytes {
            return Err(ApiError::quota(
                "the space is full; text and ink still sync",
            ));
        }
    }
    let _busy = Busy::take(&state, &ids)?;
    state
        .store
        .blob_begin(&ids.space, &ids.blob, size, now_ms())
        .await?;
    let row = receive(&state, &ids, size, 0, body).await?;
    let status = if row.complete {
        StatusCode::CREATED
    } else {
        StatusCode::ACCEPTED
    };
    Ok(upload_response(status, &row))
}

pub async fn patch(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, bid)): Path<(String, String)>,
    body: Body,
) -> Result<Response, ApiError> {
    let ids = ids(&state, &headers, &sid, &bid, true).await?;
    let offset = header_u64(&headers, &UPLOAD_OFFSET)?
        .ok_or_else(|| ApiError::bad_request("Upload-Offset is required"))?;
    let _busy = Busy::take(&state, &ids)?;
    let row = state
        .store
        .blob(&ids.space, &ids.blob)
        .await?
        .ok_or_else(|| ApiError::not_found("no upload for this blob; start with PUT"))?;
    if row.complete {
        return Ok(upload_response(StatusCode::NO_CONTENT, &row));
    }
    if offset != row.offset {
        let mut response =
            ApiError::conflict("Upload-Offset does not match the stored offset").into_response();
        response.headers_mut().extend(upload_headers(&row));
        return Ok(response);
    }
    let row = receive(&state, &ids, row.size, offset, body).await?;
    Ok(upload_response(StatusCode::NO_CONTENT, &row))
}

pub async fn head(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, bid)): Path<(String, String)>,
) -> Result<Response, ApiError> {
    let ids = ids(&state, &headers, &sid, &bid, false).await?;
    let row = state
        .store
        .blob(&ids.space, &ids.blob)
        .await?
        .ok_or_else(|| ApiError::not_found("no such blob"))?;
    let mut response = upload_response(StatusCode::OK, &row);
    if row.complete {
        response
            .headers_mut()
            .insert(header::CONTENT_LENGTH, HeaderValue::from(row.size));
    }
    Ok(response)
}

/// Parses a single `bytes=` range against a blob of `size` bytes.
fn parse_range(value: &str, size: u64) -> Option<(u64, u64)> {
    let spec = value.trim().strip_prefix("bytes=")?;
    if spec.contains(',') {
        return None;
    }
    let (start, end) = spec.split_once('-')?;
    let (start, end) = match (start.trim(), end.trim()) {
        ("", suffix) => {
            let n: u64 = suffix.parse().ok()?;
            if n == 0 {
                return None;
            }
            (size.saturating_sub(n), size.checked_sub(1)?)
        }
        (s, "") => (s.parse().ok()?, size.checked_sub(1)?),
        (s, e) => (
            s.parse().ok()?,
            e.parse::<u64>().ok()?.min(size.checked_sub(1)?),
        ),
    };
    (start <= end && start < size).then_some((start, end))
}

pub async fn get(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path((sid, bid)): Path<(String, String)>,
) -> Result<Response, ApiError> {
    use tokio::io::AsyncReadExt as _;

    let ids = ids(&state, &headers, &sid, &bid, false).await?;
    let row = state
        .store
        .blob(&ids.space, &ids.blob)
        .await?
        .filter(|r| r.complete)
        .ok_or_else(|| ApiError::not_found("no such blob"))?;
    let mut file = tokio::fs::File::open(blob_path(&state.blob_dir, &ids.space, &ids.blob))
        .await
        .map_err(|_| ApiError::not_found("blob file missing"))?;
    let (status, start, len) = match headers.get(header::RANGE).and_then(|v| v.to_str().ok()) {
        None => (StatusCode::OK, 0, row.size),
        Some(range) => match parse_range(range, row.size) {
            Some((start, end)) => (StatusCode::PARTIAL_CONTENT, start, end - start + 1),
            None => {
                let mut response = ApiError::new(
                    StatusCode::RANGE_NOT_SATISFIABLE,
                    "bad_request",
                    "range outside the blob",
                )
                .into_response();
                if let Ok(v) = HeaderValue::from_str(&format!("bytes */{}", row.size)) {
                    response.headers_mut().insert(header::CONTENT_RANGE, v);
                }
                return Ok(response);
            }
        },
    };
    file.seek(SeekFrom::Start(start)).await.map_err(io_error)?;
    Metrics::add(&state.metrics.blob_bytes_downloaded_total, len);
    let stream = tokio_util::io::ReaderStream::new(file.take(len));
    let mut response = Response::new(Body::from_stream(stream));
    *response.status_mut() = status;
    let h = response.headers_mut();
    h.insert(
        header::CONTENT_TYPE,
        HeaderValue::from_static("application/octet-stream"),
    );
    h.insert(header::CONTENT_LENGTH, HeaderValue::from(len));
    h.insert(header::ACCEPT_RANGES, HeaderValue::from_static("bytes"));
    if status == StatusCode::PARTIAL_CONTENT
        && let Ok(v) =
            HeaderValue::from_str(&format!("bytes {}-{}/{}", start, start + len - 1, row.size))
    {
        h.insert(header::CONTENT_RANGE, v);
    }
    Ok(response)
}

#[derive(Deserialize)]
pub struct Live {
    blob_ids: Vec<String>,
}

pub async fn live(
    State(state): State<AppRef>,
    headers: HeaderMap,
    Path(sid): Path<String>,
    Json(req): Json<Live>,
) -> Result<StatusCode, ApiError> {
    let token = state.authenticate_device(&headers)?;
    let space = decode(&sid, 16, "space id")?;
    state.require_writer(&space, &token.person).await?;
    if req.blob_ids.len() > 20_000 {
        return Err(ApiError::bad_request("send at most 20000 ids per request"));
    }
    let ids = req
        .blob_ids
        .iter()
        .map(|id| decode(id, 32, "blob id"))
        .collect::<Result<Vec<_>, _>>()?;
    state.store.blob_mark_live(&space, ids, now_ms()).await?;
    Ok(StatusCode::NO_CONTENT)
}

#[cfg(test)]
mod tests {
    use super::parse_range;

    #[test]
    fn ranges() {
        assert_eq!(parse_range("bytes=0-9", 100), Some((0, 9)));
        assert_eq!(parse_range("bytes=90-", 100), Some((90, 99)));
        assert_eq!(parse_range("bytes=-10", 100), Some((90, 99)));
        assert_eq!(parse_range("bytes=50-500", 100), Some((50, 99)));
        assert_eq!(parse_range("bytes=100-", 100), None);
        assert_eq!(parse_range("bytes=0-1,5-6", 100), None);
        assert_eq!(parse_range("bytes=0-0", 0), None);
    }
}
