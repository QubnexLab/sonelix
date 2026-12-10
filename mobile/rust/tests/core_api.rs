//! Host-side tests for the mobile engine's public surface.
//!
//! These run without a phone or network: engine setup, the signed-out boundary, and
//! (with `--features test-support`) the JSON mappings that the Flutter screens parse.

use ytm_mobile_core::api;

#[tokio::test]
async fn init_is_idempotent_and_signed_out_stays_honest() {
    let dir = std::env::temp_dir().join(format!("ytm-mobile-core-{}", std::process::id()));
    api::init(dir.to_string_lossy().into_owned(), Some("en".into()), Some("US".into()), false).expect("init");
    assert!(api::is_initialized());
    assert!(dir.is_dir(), "the engine creates its private data directory");
    assert_eq!(api::data_dir().expect("data dir"), dir.to_string_lossy().to_string());

    // A hot restart initializes again: locale and Restricted Mode update, nothing resets.
    api::init(dir.to_string_lossy().into_owned(), Some("de".into()), Some("DE".into()), true).expect("re-init");
    api::set_locale("en".into(), "US".into()).expect("locale");
    api::set_restricted(false).expect("restricted");

    assert!(!api::is_signed_in().expect("signed-in state"));

    let library: serde_json::Value = serde_json::from_str(&api::library().await.expect("library")).expect("library json");
    assert_eq!(library["signed_in"], false);
    assert!(library["songs"].as_array().is_some_and(Vec::is_empty));
    assert!(library["playlists"].as_array().is_some_and(Vec::is_empty));

    api::sign_out().expect("sign out is harmless signed out");
    assert!(!api::is_signed_in().expect("still signed out"));
}

#[cfg(feature = "test-support")]
#[test]
fn page_and_lyrics_json_keep_their_fields_and_timing() {
    use ytm_mobile_core::api::test_support;

    assert_eq!(test_support::search_filter_name("songs"), "Songs");
    assert_eq!(test_support::search_filter_name("albums"), "Albums");
    assert_eq!(test_support::search_filter_name("artists"), "Artists");
    assert_eq!(test_support::search_filter_name("playlists"), "Playlists");
    assert_eq!(test_support::search_filter_name("community"), "Community");
    assert_eq!(test_support::search_filter_name("podcasts"), "Podcasts");
    assert_eq!(test_support::search_filter_name("whatever"), "Songs");

    let collection: serde_json::Value =
        serde_json::from_str(&test_support::sample_collection_json().expect("collection json")).expect("json");
    assert_eq!(collection["id"], "VLPLtest");
    assert_eq!(collection["title"], "Road trip");
    assert_eq!(collection["owned"], true);
    assert_eq!(collection["tracks"][0]["title"], "A song");
    assert_eq!(collection["tracks"][0]["artists"][0]["name"], "An artist");
    assert_eq!(collection["sorts"][0]["name"], "Manual order");
    assert_eq!(collection["sorts"][0]["manual"], true);
    assert!(collection["byline"].as_str().is_some_and(|b| b.contains("You")));

    let lyrics: serde_json::Value = serde_json::from_str(
        &test_support::lyrics_json_from_lrc("LRCLib", "[00:12.34]First line\n[00:15.00]Second line", 20_000)
            .expect("lyrics json"),
    )
    .expect("json");
    assert_eq!(lyrics["source"], "LRCLib");
    assert_eq!(lyrics["synced"], true);
    assert_eq!(lyrics["lines"][0]["start_ms"], 12_340);
    assert_eq!(lyrics["lines"][0]["text"], "First line");
}
