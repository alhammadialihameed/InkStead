// SPDX-License-Identifier: AGPL-3.0-or-later

//! Token-bucket rate limits keyed by a string (an IP address, a device).

use std::collections::HashMap;
use std::sync::Mutex;
use std::time::{Duration, Instant};

#[derive(Debug, Clone, Copy)]
pub struct Rate {
    /// Tokens added per second.
    pub per_second: f64,
    /// Bucket size.
    pub burst: f64,
}

impl Rate {
    pub const fn new(per_second: f64, burst: f64) -> Rate {
        Rate { per_second, burst }
    }

    pub const fn per_hour(count: f64) -> Rate {
        Rate {
            per_second: count / 3600.0,
            burst: count,
        }
    }

    pub const fn per_minute(count: f64) -> Rate {
        Rate {
            per_second: count / 60.0,
            burst: count,
        }
    }
}

struct Bucket {
    tokens: f64,
    updated: Instant,
}

#[derive(Default)]
pub struct RateLimiter {
    buckets: Mutex<HashMap<String, Bucket>>,
}

impl RateLimiter {
    /// Takes one token for `key`. On refusal returns how long to wait.
    pub fn check(&self, key: &str, rate: Rate) -> Result<(), Duration> {
        let now = Instant::now();
        let mut buckets = self.buckets.lock().expect("rate limiter lock");
        let bucket = buckets.entry(key.to_string()).or_insert(Bucket {
            tokens: rate.burst,
            updated: now,
        });
        let elapsed = now.duration_since(bucket.updated).as_secs_f64();
        bucket.tokens = (bucket.tokens + elapsed * rate.per_second).min(rate.burst);
        bucket.updated = now;
        if bucket.tokens >= 1.0 {
            bucket.tokens -= 1.0;
            Ok(())
        } else {
            let wait = (1.0 - bucket.tokens) / rate.per_second;
            Err(Duration::from_secs_f64(wait.clamp(0.001, 86_400.0)))
        }
    }

    /// Forgets buckets untouched for an hour or more.
    pub fn cleanup(&self) {
        let now = Instant::now();
        self.buckets
            .lock()
            .expect("rate limiter lock")
            .retain(|_, b| now.duration_since(b.updated) < Duration::from_secs(3600));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn refuses_after_burst() {
        let limiter = RateLimiter::default();
        let rate = Rate::new(1.0, 3.0);
        for _ in 0..3 {
            assert!(limiter.check("a", rate).is_ok());
        }
        assert!(limiter.check("a", rate).is_err());
        assert!(limiter.check("b", rate).is_ok());
    }
}
