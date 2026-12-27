# Google OAuth review — Sonelix Android

Status: preparation only. A signed APK, provider mocks and a successful local install do not establish OAuth approval. The steps below are instructions for the project owner; they are not a claim that the Google Cloud Console has already been changed or that Google has approved the app.

## Certificates and client IDs involved

| Item | Value | Action |
| --- | --- | --- |
| Android package ID | `dev.ytmrs.ytm_mobile` | Must match the Android OAuth client exactly. |
| New release certificate SHA-1 | `3F:D5:87:01:26:B1:7B:2B:A6:55:C8:CE:98:B5:51:EA:00:BF:FC:71` | Add to the Android OAuth client for new signed builds from `1.3.2+16` onward. |
| New release certificate SHA-256 | `7b694db149a22f975985cd431995cb1776ada742c6d9441b50a495ba75656bb9` | Not entered in Google Cloud; recorded for updater and release verification. |
| Existing Web OAuth client | `345171866611-9nvg6gd9g18ohaorlp4qnrnplmf2or7t.apps.googleusercontent.com` | Preserve unchanged. The app passes it to `GoogleSignIn.serverClientId`. |
| Old installed app certificate SHA-256 | `be1a65b50a4a092a1dab0954c32d43d338414d3da5db29b7d70d82cb84f25a57` | Do not replace the old app's configuration unless the owner decides to stop supporting that install. |

The SHA-1 above comes from the signed `1.3.2+16` universal APK. Re-check it with `apksigner verify --print-certs Sonelix-Android-universal.apk`; older build-tools print `Signer #1 certificate SHA-1 digest:`, while build-tools 37 may print `V2 Signer: certificate SHA-1 digest:`. Enter the fingerprint in console format with colon-separated uppercase hex.

## Exact Google Cloud Console steps

Perform these steps in the Google Cloud project that already contains the Web OAuth client above. Do not create a second Google Cloud project for Sonelix unless the owner deliberately migrates the whole project.

1. Open [Google Cloud Console credentials](https://console.cloud.google.com/apis/credentials) and select the correct project. Confirm the project contains the Web client `345171866611-9nvg6gd9g18ohaorlp4qnrnplmf2or7t.apps.googleusercontent.com`.
2. **Do not edit, recreate, rotate or delete the Web client.** Sonelix uses that exact Web client ID as `serverClientId`. Changing it would break Google Sign-In for every installed build.
3. In the same project, find the OAuth client for Android. If one already exists for `dev.ytmrs.ytm_mobile`, open it. If none exists, choose **Create credentials → OAuth client ID → Application type: Android**.
4. For a new Android client, give it a recognizable name such as `Sonelix Android release`, then enter package name `dev.ytmrs.ytm_mobile`. Do not use the debug application ID `dev.ytmrs.ytm_mobile.debug` for the release client.
5. In **SHA-1 fingerprints** (shown as SHA-1 certificate fingerprints or signing certificate fingerprints), add:
   `3F:D5:87:01:26:B1:7B:2B:A6:55:C8:CE:98:B5:51:EA:00:BF:FC:71`
   Save the client. If an existing Android client already has a different SHA-1, add the new fingerprint rather than removing the old one unless the owner has decided to retire the old signed app.
6. If Google Play App Signing is ever enabled for this app, add the Play App signing certificate SHA-1 from Play Console as a second Android fingerprint. That certificate is different from the uploaded APK certificate. Do not guess it; copy it from Play Console before entering it.
7. Open [APIs & Services → Library](https://console.cloud.google.com/apis/library) and confirm **YouTube Data API v3** is enabled for the same project. If it is not, enable it. Review quotas before testing with a large library.
8. Open **Google Auth Platform → Branding** (or **APIs & Services → OAuth consent screen** in the older console). Set the app name, support email and developer contact information used for Sonelix.
9. Set the audience. Use **External** for public distribution unless the owner has a Google Workspace internal distribution reason. Complete every required registration field, including authorized domains only if they are actually needed and owned.
10. Under **Data Access**, review the scopes Sonelix requests:
    - `email`
    - `profile`
    - `https://www.googleapis.com/auth/youtube.readonly`
    The YouTube scope is read-only and is used to list the listener's own playlists and playlist items. Sonelix does not request write scopes.
11. Add the privacy policy and homepage/terms URLs required by the consent screen. The privacy policy must explain collection, sharing, retention, deletion, revocation and the Google API Services User Data Policy, including Limited Use.
12. For testing before verification, add authorized test users under **Audience → Test users**. Use accounts the owner controls. Do not treat a successful test-user sign-in as public verification.
13. After the owner completes the console changes, capture evidence without exposing tokens: the Android client's package name and SHA-1 list, the unchanged Web client ID, YouTube Data API v3 enabled, and the consent screen audience/test users. Store this evidence outside the public repository if it contains personal account details.

## App behavior to verify

With an authorized test account, record the complete consent flow from **Settings → Connected accounts**:

1. Start Google sign-in from a signed release APK.
2. Confirm the requested scopes and the account chooser.
3. Complete the playlist shortcut and confirm a private test playlist and its tracks appear.
4. Restart the app and confirm automatic sync restores the connection without asking for credentials again.
5. Switch accounts and disconnect. Confirm local Google credentials, profile and sync metadata are removed while local playlists remain.
6. Check the Google account's third-party connections and remove access if revocation needs to be confirmed. Revocation is best effort; do not claim it succeeded without evidence.
7. Repeat with a second authorized test account and keep guest playback available.

Expected failure signatures are useful evidence but do not prove approval:

- An incorrect or missing SHA-1 commonly appears as Google Sign-In error `10`, `developerError`, or an invalid-client error during account selection.
- A Web client from another project can produce a client/type mismatch.
- A missing YouTube Data API enablement appears as an API disabled or permission error after consent.

## Review and publication

Review scopes in Google Auth Platform → Data Access and prepare the verification video and scope explanations in Verification Center. Use synthetic playlist content. Show the client/project association to reviewers without recording credentials, tokens or unrelated personal data. A signed APK, a successful local install and console screenshots alone do not establish OAuth verification or approval.

The app uses secure storage for Google session data, counts and a snapshot of up to 50 playlist records. Track rows are held in memory. Sync requests up to 20 pages of 50 records per endpoint; measure quota use with representative libraries before rollout.

## Android Play Protect

Record the exact warning, installer source, Android/Play services versions, package, APK digest and certificate. Distinguish unknown-source permission, Play Protect scanning or blocking, and an OAuth unverified-app screen. Keep protections enabled. Compare with the signed manifest, inspect the Play Console security report if available and submit a suspected false positive through Google's official review channel if warranted. No warning cause has been confirmed. `REQUEST_INSTALL_PACKAGES` supports user-confirmed GitHub updates; review eligibility or omit this flow for Play distribution.

References: [OAuth verification](https://support.google.com/cloud/answer/9110914), [Google API user data policy](https://developers.google.com/terms/api-services-user-data-policy), [Play Protect](https://developers.google.com/android/play-protect).