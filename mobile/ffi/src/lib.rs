//! The C ABI bridge between the shared ytm-rs engine and the Flutter client.
//!
//! The Dart side sends one JSON request per call:
//!
//! ```json
//! {"method":"home","params":{"params":null,"auth":false}}
//! ```
//!
//! and gets back `{"ok":true,"data":...}` or `{"ok":false,"error":"..."}`. Two exported
//! symbols (`ytm_invoke` and `ytm_free_string`) keep the build free of a code generator,
//! while the payloads are the JSON DTOs the engine already produces for desktop.
//!
//! The engine crate (`ytm_mobile_core`) remains a plain rlib so it can be tested on the
//! host; this crate only adds the cdylib/staticlib Android and iOS load.

use std::ffi::{c_char, CStr, CString};
use std::sync::OnceLock;

use anyhow::{Context, Result, anyhow};
use serde_json::{Value, json};

use ytm_mobile_core::api;

static RUNTIME: OnceLock<tokio::runtime::Runtime> = OnceLock::new();

/// The tokio runtime shared by every engine call. Building it is deferred until the
/// first asynchronous method (so a Dart process that never signs in pays nothing).
fn runtime() -> Result<&'static tokio::runtime::Runtime> {
    if let Some(runtime) = RUNTIME.get() {
        return Ok(runtime);
    }
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .worker_threads(2)
        .enable_all()
        .thread_name("ytm-engine")
        .build()
        .context("start the engine runtime")?;
    // Another isolate can win the race; both runtimes are equivalent, so keep whichever
    // was installed first.
    let _ = RUNTIME.set(runtime);
    RUNTIME.get().ok_or_else(|| anyhow!("the engine runtime could not be started"))
}

fn init_logging() {
    #[cfg(target_os = "android")]
    {
        static ONCE: std::sync::Once = std::sync::Once::new();
        ONCE.call_once(|| {
            android_logger::init_once(
                android_logger::Config::default().with_max_level(log::LevelFilter::Debug),
            );
        });
    }
}

fn dispatch(request: &str) -> String {
    init_logging();
    log::debug!("ytm_ffi: dispatch request: {}", request);
    let result = serde_json::from_str::<Value>(request)
        .map_err(anyhow::Error::from)
        .and_then(|request| {
            let method = request
                .get("method")
                .and_then(Value::as_str)
                .ok_or_else(|| anyhow!("the request has no method"))?;
            let params = request.get("params").cloned().unwrap_or(Value::Null);
            call(method, &params)
        });
    let response = match result {
        Ok(data) => json!({"ok": true, "data": data}).to_string(),
        Err(error) => {
            let err_str = format!("{error:#}");
            log::debug!("ytm_ffi: dispatch error: {}", err_str);
            json!({"ok": false, "error": err_str}).to_string()
        }
    };
    log::debug!("ytm_ffi: dispatch response: {}", response);
    response
}

fn call(method: &str, p: &Value) -> Result<Value> {
    log::debug!("ytm_ffi: call method={}, params={}", method, p);
    let result = match method {
        "ping" => Ok(json!({"pong": true, "version": env!("CARGO_PKG_VERSION")})),

        // Engine and settings.
        "init" => {
            api::init(
                arg_str(p, "dataDir")?,
                opt_str(p, "hl")?,
                opt_str(p, "gl")?,
                opt_bool(p, "restricted")?.unwrap_or(false),
            )?;
            Ok(Value::Null)
        }
        "isInitialized" => Ok(Value::Bool(api::is_initialized())),
        "dataDir" => Ok(Value::String(api::data_dir()?)),
        "setLocale" => {
            api::set_locale(arg_str(p, "hl")?, arg_str(p, "gl")?)?;
            Ok(Value::Null)
        }
        "setRestricted" => {
            api::set_restricted(arg_bool(p, "on")?)?;
            Ok(Value::Null)
        }

        // Account.
        "isSignedIn" => Ok(Value::Bool(api::is_signed_in()?)),
        "signIn" => Ok(payload(runtime()?.block_on(api::sign_in(arg_str(p, "cookie")?))?)),
        "restoreSession" => {
            Ok(payload(runtime()?.block_on(api::restore_session(arg_str(p, "cookie")?))?))
        }
        "signOut" => {
            api::sign_out()?;
            Ok(Value::Null)
        }
        "account" => Ok(optional_payload(runtime()?.block_on(api::account())?)),

        // Browse and search.
        "home" => Ok(payload(runtime()?.block_on(api::home(opt_str(p, "params")?, arg_bool(p, "auth")?))?)),
        "homeMore" => Ok(payload(runtime()?.block_on(api::home_more(arg_str(p, "token")?, arg_bool(p, "auth")?))?)),
        "moods" => Ok(payload(runtime()?.block_on(api::moods(arg_bool(p, "auth")?))?)),
        "mood" => Ok(payload(runtime()?.block_on(api::mood(arg_str(p, "params")?, arg_bool(p, "auth")?))?)),
        "search" => Ok(payload(runtime()?.block_on(api::search(
            arg_str(p, "query")?,
            arg_str(p, "filter")?,
            arg_bool(p, "auth")?,
        ))?)),
        "searchMore" => Ok(payload(runtime()?.block_on(api::search_more(arg_str(p, "token")?, arg_bool(p, "auth")?))?)),
        "suggestions" => Ok(payload(runtime()?.block_on(api::suggestions(arg_str(p, "input")?, arg_bool(p, "auth")?))?)),
        "album" => Ok(payload(runtime()?.block_on(api::album(arg_str(p, "id")?))?)),
        "playlist" => Ok(payload(runtime()?.block_on(api::playlist(
            arg_str(p, "id")?,
            arg_bool(p, "auth")?,
            opt_u32(p, "limit")?,
        ))?)),
        "artist" => Ok(payload(runtime()?.block_on(api::artist(arg_str(p, "id")?, arg_bool(p, "auth")?))?)),
        "song" => Ok(optional_payload(runtime()?.block_on(api::song(arg_str(p, "videoId")?, arg_bool(p, "auth")?))?)),
        "library" => Ok(payload(runtime()?.block_on(api::library())?)),

        // Playback support.
        "resolveStream" => Ok(payload(runtime()?.block_on(api::resolve_stream(arg_str(p, "videoId")?, arg_bool(p, "aac")?))?)),
        "warmSolver" => {
            runtime()?.block_on(api::warm_solver())?;
            Ok(Value::Null)
        }
        "lyrics" => {
            let text = runtime()?.block_on(api::lyrics(arg_str(p, "videoId")?))?;
            Ok(text.map(Value::String).unwrap_or(Value::Null))
        }
        "syncedLyrics" => Ok(optional_payload(runtime()?.block_on(api::synced_lyrics(
            arg_str(p, "videoId")?,
            arg_str(p, "title")?,
            arg_str(p, "artist")?,
            opt_str(p, "album")?,
            opt_u32(p, "durationSecs")?,
        ))?)),
        "radio" => Ok(payload(runtime()?.block_on(api::radio(
            arg_str(p, "videoId")?,
            opt_str(p, "mix")?,
            arg_bool(p, "auth")?,
            arg_u32(p, "limit")?,
        ))?)),

        // Account actions.
        "setLike" => {
            runtime()?.block_on(api::set_like(arg_str(p, "videoId")?, arg_bool(p, "like")?))?;
            Ok(Value::Null)
        }
        "saveSong" => {
            runtime()?.block_on(api::save_song(arg_str(p, "videoId")?, arg_bool(p, "save")?))?;
            Ok(Value::Null)
        }
        "saveCollection" => {
            runtime()?.block_on(api::save_collection(arg_str(p, "playlistId")?, arg_bool(p, "save")?))?;
            Ok(Value::Null)
        }
        "setSubscribed" => {
            runtime()?.block_on(api::set_subscribed(arg_str(p, "channelId")?, arg_bool(p, "on")?))?;
            Ok(Value::Null)
        }
        "createPlaylist" => Ok(Value::String(runtime()?.block_on(api::create_playlist(
            arg_str(p, "title")?,
            opt_str(p, "videoId")?,
        ))?)),
        "addToPlaylist" => Ok(Value::Bool(runtime()?.block_on(api::add_to_playlist(
            arg_str(p, "playlistId")?,
            arg_vec_str(p, "videoIds")?,
            arg_bool(p, "skipDuplicates")?,
        ))?)),
        "deletePlaylist" => {
            runtime()?.block_on(api::delete_playlist(arg_str(p, "playlistId")?))?;
            Ok(Value::Null)
        }
        "playlistMore" => Ok(payload(runtime()?.block_on(api::playlist_more(arg_str(p, "token")?, arg_bool(p, "auth")?))?)),

        other => Err(anyhow!("unknown engine method `{other}`")),
    };
    log::debug!("ytm_ffi: call result: {:?}", result);
    result
}

/// A method's DTO already is JSON; fall back to a string for plain-text payloads.
fn payload(text: String) -> Value {
    serde_json::from_str(&text).unwrap_or(Value::String(text))
}

fn optional_payload(text: Option<String>) -> Value {
    text.map(payload).unwrap_or(Value::Null)
}

fn field<'a>(params: &'a Value, key: &str) -> Option<&'a Value> {
    params.get(key).filter(|value| !value.is_null())
}

fn arg_str(params: &Value, key: &str) -> Result<String> {
    field(params, key)
        .and_then(Value::as_str)
        .map(str::to_owned)
        .ok_or_else(|| anyhow!("missing string parameter `{key}`"))
}

fn opt_str(params: &Value, key: &str) -> Result<Option<String>> {
    match field(params, key) {
        None => Ok(None),
        Some(Value::String(text)) => Ok(Some(text.clone())),
        Some(_) => Err(anyhow!("parameter `{key}` must be a string or null")),
    }
}

fn arg_bool(params: &Value, key: &str) -> Result<bool> {
    field(params, key)
        .and_then(Value::as_bool)
        .ok_or_else(|| anyhow!("missing boolean parameter `{key}`"))
}

fn opt_bool(params: &Value, key: &str) -> Result<Option<bool>> {
    match field(params, key) {
        None => Ok(None),
        Some(Value::Bool(value)) => Ok(Some(*value)),
        Some(_) => Err(anyhow!("parameter `{key}` must be a boolean or null")),
    }
}

fn arg_u32(params: &Value, key: &str) -> Result<u32> {
    opt_u32(params, key)?.ok_or_else(|| anyhow!("missing integer parameter `{key}`"))
}

fn opt_u32(params: &Value, key: &str) -> Result<Option<u32>> {
    match field(params, key) {
        None => Ok(None),
        Some(value) => value
            .as_u64()
            .and_then(|number| u32::try_from(number).ok())
            .map(Some)
            .ok_or_else(|| anyhow!("parameter `{key}` must be a non-negative 32-bit integer")),
    }
}

fn arg_vec_str(params: &Value, key: &str) -> Result<Vec<String>> {
    let values = field(params, key)
        .and_then(Value::as_array)
        .ok_or_else(|| anyhow!("missing array parameter `{key}`"))?;
    values
        .iter()
        .map(|value| {
            value
                .as_str()
                .map(str::to_owned)
                .ok_or_else(|| anyhow!("parameter `{key}` must contain only strings"))
        })
        .collect()
}

/// Invoke one engine method. The returned string is owned by Dart and must be released
/// with [`ytm_free_string`].
///
/// # Safety
///
/// `request` must be a valid NUL-terminated UTF-8 string (or null) and must not be
/// used after this call returns.
#[unsafe(no_mangle)]
pub extern "C" fn ytm_invoke(request: *const c_char) -> *mut c_char {
    let request = if request.is_null() {
        None
    } else {
        // SAFETY: the caller promises a valid NUL-terminated string.
        unsafe { CStr::from_ptr(request) }.to_str().ok()
    };
    let response = match request {
        Some(request) => dispatch(request),
        None => json!({"ok": false, "error": "the request is not valid UTF-8"}).to_string(),
    };
    let response = response.replace('\0', "");
    CString::new(response).unwrap_or_default().into_raw()
}

/// Release a string returned by [`ytm_invoke`].
///
/// # Safety
///
/// `text` must be a pointer returned by [`ytm_invoke`] that has not been freed yet, or
/// null.
#[unsafe(no_mangle)]
pub extern "C" fn ytm_free_string(text: *mut c_char) {
    if !text.is_null() {
        // SAFETY: the caller passes back a pointer created by CString::into_raw.
        unsafe { drop(CString::from_raw(text)) };
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_malformed_request_is_an_error_not_a_panic() {
        let response: Value = serde_json::from_str(&dispatch("not json")).unwrap();
        assert_eq!(response["ok"], false);
        assert!(response["error"].as_str().unwrap().contains("expected"));
    }

    #[test]
    fn an_unknown_method_is_reported() {
        let response: Value = serde_json::from_str(&dispatch(r#"{"method":"nope"}"#)).unwrap();
        assert_eq!(response["ok"], false);
        assert!(response["error"].as_str().unwrap().contains("nope"));
    }

    #[test]
    fn ping_identifies_the_bridge() {
        let response: Value = serde_json::from_str(&dispatch(r#"{"method":"ping"}"#)).unwrap();
        assert_eq!(response["ok"], true);
        assert_eq!(response["data"]["pong"], true);
    }

    #[test]
    fn typed_parameters_are_checked() {
        assert!(arg_bool(&json!({}), "auth").is_err());
        assert!(opt_u32(&json!({"limit": -1}), "limit").is_err());
        assert_eq!(opt_u32(&json!({"limit": 42}), "limit").unwrap(), Some(42));
        assert!(arg_vec_str(&json!({"videoIds": ["a", 2]}), "videoIds").is_err());
    }
}