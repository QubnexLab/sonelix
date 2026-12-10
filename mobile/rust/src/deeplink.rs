//! Deep links are opened by Flutter and passed in as ids; this crate never parses an
//! `ytm-rs://` URL, so the desktop parser is not linked.

/// No jam link handling in the shared mobile core.
pub fn parse(_word: &str) -> Option<String> {
    None
}
