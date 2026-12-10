//! The desktop lyrics token comes from a Turnstile window in a child process. The
//! mobile client has no such window and deliberately doesn't solve the challenge itself,
//! so its lyrics use the public providers that need no token (LRCLib, Unison, YouTube
//! Music's own) and this entry point reports that the challenge is unavailable.

use std::path::PathBuf;

/// There is no Turnstile challenge window on mobile.
pub fn obtain(_profile_dir: PathBuf) -> anyhow::Result<String> {
    anyhow::bail!("the lyrics verification window is not available on mobile")
}
