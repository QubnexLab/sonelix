//! Mobile network settings.
//!
//! The desktop proxy manager also stores credentials and configures webview child
//! processes. Neither exists in the Flutter app, so this shim keeps the calls that the
//! shared API modules make (`http`, `active`, `can_switch_exit`, `CONNECT`). Android and
//! iOS use the platform proxy/network stack through reqwest; an explicit proxy can be
//! added later without changing the engine modules.

use std::path::Path;
use std::sync::OnceLock;
use std::time::Duration;

#[derive(Clone, Debug, PartialEq, Eq, Default)]
pub enum Setting {
    #[default]
    System,
    Off,
    Custom(String),
}

impl Setting {
    pub fn resolve(&self) -> Option<url::Url> {
        match self {
            Setting::Off | Setting::System => None,
            Setting::Custom(value) => url::Url::parse(value).ok(),
        }
    }
}

static ACTIVE: OnceLock<Setting> = OnceLock::new();
static HTTP: OnceLock<reqwest::Client> = OnceLock::new();

pub fn init(_data_dir: &Path) {}

pub fn active() -> &'static Setting {
    ACTIVE.get_or_init(Setting::default)
}

pub fn in_use() -> bool {
    false
}

/// The mobile client never changes Tor circuits.
pub fn can_switch_exit() -> bool {
    false
}

/// The desktop manager rotates Tor exits; the mobile app has no circuit to rotate, so
/// the check is offered and refused, matching the upstream call shape.
pub async fn new_circuit(_available: impl AsyncFn(&reqwest::Client) -> bool) -> bool {
    false
}

pub const CONNECT: Duration = Duration::from_secs(15);

pub fn http() -> reqwest::Client {
    HTTP.get_or_init(|| {
        reqwest::Client::builder()
            .user_agent("Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36")
            .connect_timeout(CONNECT)
            .pool_idle_timeout(Duration::from_secs(30))
            .read_timeout(Duration::from_secs(30))
            .build()
            .expect("the mobile HTTP client settings are valid")
    }).clone()
}
