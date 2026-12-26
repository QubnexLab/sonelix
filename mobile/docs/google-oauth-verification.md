# Google OAuth review — Sonelix Android

Status: preparation only. A signed APK, provider mocks and a successful local install do not establish OAuth approval.

## Configuration and evidence

1. In Google Cloud, confirm the Android OAuth client matches `dev.ytmrs.ytm_mobile` and the SHA-1 of the certificate signing the installed APK (`apksigner verify --print-certs`). The Android OAuth client must have the SHA-1 `3F:D5:87:01:26:B1:7B:2B:A6:55:C8:CE:98:B5:51:EA:00:BF:FC:71` added as an authorized fingerprint. Check the Play app-signing certificate separately if using Play App Signing. The Web client used for `serverClientId` must belong to the same project (`345171866611-9nvg6gd9g18ohaorlp4qnrnplmf2or7t.apps.googleusercontent.com`). Enable YouTube Data API v3.
2. Confirm the consent screen brand, support contact, audience and authorized domains. Verify domain ownership and public access to the homepage and privacy policy. The policy should explain collection, sharing, retention, deletion, revocation and Google API Services User Data Policy (including Limited Use). Check these against the shipped app before submission.
3. Review scopes in Google Auth Platform → Data Access. `email` and `profile` identify the connected account in Settings. `https://www.googleapis.com/auth/youtube.readonly` allows a listener to view their own playlists, including private ones, and expand their contents. Public access alone cannot show private playlists. Sonelix reads `playlists.list` with `mine=true` and `playlistItems.list` by playlist ID. This feature does not write to YouTube.
4. With an authorized test account, record the complete consent flow from Settings → Connected accounts, the requested scopes, the playlist shortcut, a private test playlist and its tracks, automatic sync after restart, switching and disconnect. Use synthetic playlist content. Show the client/project association to reviewers without recording credentials, tokens or unrelated personal data. Supply the review video and scope explanations in Verification Center.
5. Confirm disconnect removes local Google credentials, profile and sync metadata while local playlists remain. Google grant revocation is best effort; verify it in the Google account's third-party connections and remove access there if needed. Repeat using a second authorized account. Keep guest playback available.

The app uses secure storage for Google session data, counts and a snapshot of up to 50 playlist records. Track rows are held in memory. Sync requests up to 20 pages of 50 records per endpoint; measure quota use with representative libraries before rollout.

## Android Play Protect

Record the exact warning, installer source, Android/Play services versions, package, APK digest and certificate. Distinguish unknown-source permission, Play Protect scanning or blocking, and an OAuth unverified-app screen. Keep protections enabled. Compare with the signed manifest, inspect the Play Console security report if available and submit a suspected false positive through Google's official review channel if warranted. No warning cause has been confirmed. `REQUEST_INSTALL_PACKAGES` supports user-confirmed GitHub updates; review eligibility or omit this flow for Play distribution.

References: [OAuth verification](https://support.google.com/cloud/answer/9110914), [Google API user data policy](https://developers.google.com/terms/api-services-user-data-policy), [Play Protect](https://developers.google.com/android/play-protect).
