# YouTube / YouTube Music library access — investigation

Status: investigated 2026-12-17 for Sonelix 1.3.2+16. Principle: only official,
documented provider endpoints are used; nothing is scraped, reverse-engineered
or worked around.

## What the official YouTube Data API v3 supports

| Surface | Official? | Sonelix status |
| --- | --- | --- |
| Owned playlists (`playlists.list?mine=true`) | Yes | Synced, music-filtered (category 10) |
| Playlist tracks (`playlistItems.list`) | Yes | Synced with title, channel, thumbnail, ISO-8601 duration |
| Liked videos ("Liked music") | Yes, indirect | `channels.list?part=contentDetails&mine=true` -> `relatedPlaylists.likes` (the "LL" playlist) -> `playlistItems.list?playlistId=LL`. Implemented as a music-filtered "Liked music" playlist; any refusal or empty result skips it without failing the sync |
| Watch Later ("WL") | No reliable official route | `playlistItems.list?playlistId=WL` is not documented as accessible for the authorized user and commonly returns nothing; not implemented |
| Uploads (`relatedPlaylists.uploads`) | Yes | Not shown — uploads are the user's own channel content, not a listening library; can be added the same way as LL if wanted |

## What has no official API

- **YouTube Music library** (songs/albums saved in YouTube Music, including
  Premium downloads): there is no public YouTube Music API. The only tools that
  reach it (ytmusicapi and similar) talk to internal, reverse-engineered
  InnerTube endpoints. Using them would bypass provider restrictions, so
  Sonelix does not. YouTube Music "Liked music" is the same LL playlist as
  YouTube likes and is covered above.
- **Recently played / history**: no official endpoint for the authorized user's
  YouTube Music history.

## Spotify comparison

- Saved tracks ("liked songs") are officially readable with the already-granted
  `user-library-read` scope (`GET /v1/me/tracks`). Sonelix syncs the saved-track
  total. Listing every saved track is also officially possible, but in-app
  playback would require Spotify Premium plus the Web Playback SDK / Connect
  SDK, which Sonelix does not integrate; a read-only, unplayable list was
  therefore not added. This is a product limitation, not an API restriction.

## Sources

- YouTube Data API v3 reference: playlists.list (`mine` returns owned playlists
  only), channels.list (`contentDetails.relatedPlaylists`), playlistItems.list —
  developers.google.com/youtube/v3/docs.
- No public YouTube Music API: confirmed by the absence of any documented
  endpoints in Google's developer documentation and by third-party tooling
  documentation describing InnerTube as unofficial.
