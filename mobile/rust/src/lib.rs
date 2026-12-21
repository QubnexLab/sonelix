//! The shared ytm-rs engine for the Flutter mobile client.
//!
//! The modules below are the upstream sources, compiled from `src/` rather than copied,
//! so search, metadata, playlists, stream resolution and account handling stay one
//! implementation across desktop and mobile. A small `backend` shim supplies the data
//! types that `ytm.rs` uses; desktop-only entry points (webview sign-in, yt-dlp, updates,
//! tray, UI) are not part of this crate.
//!
//! This crate is a plain rlib so it can be tested on the build host. The Flutter Rust
//! Bridge cdylib/staticlib lives in `../ffi`, which includes [`api`] and re-exports the
//! engine modules it needs.
//!
//! Playback is deliberately not here: the platform player (Media3 / AVPlayer) owns audio
//! output, while this crate resolves the authorized stream URL.

// First: its tr! is used everywhere after.
#[macro_use]
#[path = "../../../src/i18n.rs"]
pub mod i18n;

#[path = "../../../src/locale.rs"]
pub mod locale;

#[path = "../../../src/model.rs"]
pub mod model;

pub mod backend;
// Shared with the desktop crate; the mobile API does not call them yet.
#[allow(dead_code)]
mod deeplink;

#[path = "../../../src/link.rs"]
#[allow(dead_code)]
mod link;

pub mod proxy;

#[path = "../../../src/vault.rs"]
mod vault;

#[path = "../../../src/jsc.rs"]
pub mod jsc;

#[path = "../../../src/innertube.rs"]
pub mod innertube;

#[path = "../../../src/webmusic.rs"]
pub mod webmusic;

#[path = "../../../src/ytmapi.rs"]
pub mod ytmapi;

#[path = "../../../src/ytm.rs"]
pub mod ytm;

#[path = "../../../src/lyrics_cache.rs"]
mod lyrics_cache;

#[path = "../../../src/lyrics.rs"]
pub mod lyrics;

mod turnstile;

pub mod api;

use std::time::{SystemTime, UNIX_EPOCH};

/// Unix seconds, the clock the upstream engine uses.
pub fn unix_secs() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0)
}

/// Unix milliseconds.
pub fn unix_ms() -> u64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_millis() as u64).unwrap_or(0)
}
