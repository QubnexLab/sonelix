# Sonelix Design Audit (1.2.0 planning)

Date: 2026-12-16  
Scope: Android-first Flutter UI, with iOS adaptation notes.  
Rule: inspiration only. No proprietary assets/branding copied. Reuse of open-source code requires license check before import.

## Sources reviewed (patterns/licensing)

| Source | Type | License / note | Useful patterns | Do not copy |
|---|---|---|---|---|
| Metrolist (MetrolistGroup/Metrolist) | Open source (GPL-3.0) | GPL-compatible with Sonelix | Material-forward now-playing, queue/lyrics access, theme personalization | Exact layouts/assets/code without attribution/compatibility review |
| SimpMusic (maxrave-dev/SimpMusic) | Open source (GPL-3.0) | GPL-compatible; check file-level notices | Strong now-playing hierarchy, lyrics focus, adaptive mobile layouts | Branding, proprietary artwork, copied screens |
| Spotube (KRTirtho/spotube) | Open source (BSD-4-Clause/other project terms per repo) | **License review required before any code reuse** | Desktop/mobile adaptive navigation, clean library sections | Any code/assets before license compatibility confirmed |
| YesPlayMusic (qier222/YesPlayMusic) | Open source (MIT) | MIT is permissive but keep attribution if code reused | Minimal typography, playlist grid discipline, calm spacing | Visual identity/branding |
| Apple Music | Proprietary reference | No asset/code reuse | Artwork-first player, strong typography hierarchy, restrained motion | Apple icons/fonts/branding/layout clones |
| Spotify | Proprietary reference | No asset/code reuse | Clear content hierarchy, quick actions, playlist cards | Branding/colors/copy/layout clones |
| YouTube Music | Proprietary reference | No asset/code reuse | Mobile-first discovery, shelf patterns, now-playing gestures | Branding/assets |
| Material 3 / Expressive | Design guidance | Public guidance | Dynamic color, tonal surfaces, motion tokens, accessibility baselines | N/A |
| Apple HIG | Design guidance | Public guidance | Safe areas, Dynamic Type, VoiceOver, native navigation expectations | N/A |
| Flutter adaptive/responsive | Design guidance | Public guidance | Breakpoints, safe area, large text, foldables/tablets | N/A |

## Current Sonelix baseline (inspected)

Screens/components present in source:
- Shell: `app_shell.dart`, mini-player, destination stack, settings sheet.
- Home/Explore/Search/Library/History/Playlists/Stats/Artist/Playlist/Album.
- Player: now-playing, queue sheet, lyrics, audio output, media button service.
- Theme system: 7 palettes (`Studio`, `YTM-RS`, `Apple Music`, `Material 3`, `Fluent`, `Spicy`, `Classic`), tokens, glass, controller, Live Studio overrides.

Observed gaps from code inspection:
- Theme selection used plain chips (low preview fidelity) -> improved to real preview cards.
- No AMOLED/high-contrast/accent controls exposed in settings -> added.
- Debug design overrides were not guarded by debug-mode at theme layer -> hardened (`DevDesignOverrides.active` requires `kDebugMode`).
- Palette set limited to 7 -> added 6 original palettes (Midnight Violet, Rose Aurora, Ocean Blue, Emerald Forest, Sunset Amber, Monochrome) with backward-compatible existing names.
- Some UI strings had encoding artifacts (`??`, garbled About separator) -> fixed in settings sheet.
- Many screens still use direct `Theme.of(context)`/hard-coded spacing; full tokenization remains incremental.

## Sonelix 1.2.0 visual direction (original)

**Identity:** "Violet signal + rose energy + midnight depth" (existing Sonelix brand colors).  
**Principles:** artwork-led, readable at arm?s length, one-thumb controls, calm motion, no visual cloning.

### Design tokens to centralize (next passes)
- Color: palette + semantic roles (surface/outline/selected/disabled) + AMOLED black + optional accent seed + high-contrast mode.
- Type: display/headline/title/body/label with consistent weight/line-height; support Dynamic Type / large text.
- Space: 4dp grid (existing) applied consistently to cards/lists/sheets.
- Radius: small 10 / medium 16 / large 24 / pill.
- Motion: 120/180/240ms standard, 0 when reduce-motion.
- Components: cards, list rows, chips, icon buttons, sheets, mini-player, progress/seek.

### Screen priorities (evidence-based)
1. **Now Playing** (highest impact): adaptive artwork, clear transport cluster, no overlap on small screens, 5 selectable original layouts.
2. **Home/Explore/Search**: consistent shelf headers, card sizes, artwork radius, empty/loading/error states.
3. **Library/History/Playlists/Stats**: denser but readable rows, filters/sort, real-data empty states.
4. **Settings/Theme**: preview cards, instant apply, AMOLED/contrast/accent, backup/update/about polish.
5. **Mini-player/Queue/Lyrics**: smooth transition, legible active lyric line, tap-to-seek only when timestamped.

## Accessibility / performance checklist
- Contrast: check primary/on-primary, text on artwork overlays, selected/disabled states in every palette (light/dark/AMOLED/high-contrast).
- Touch targets >= 48dp; semantic labels for icon-only controls.
- Large text / Dynamic Type: no clipped controls in player/settings/sheets.
- Motion: respect reduce-motion/disable animations; avoid continuous expensive blur.
- Performance: avoid concurrent Gradle+emulator on 8GB host; profile scrolling/animations in profile mode; minimize artwork decode size.

## Verification status (this pass)
- Real code changes made: theme override safety guard, AMOLED/high-contrast/accent settings, 6 new original palettes, theme preview cards, settings polish.
- Analyze: clean. Tests: 91 passed (baseline confirmed before this pass).
- Screenshot/visual QA matrix: **not complete** in this pass; requires systematic capture across all screens/themes on emulator/device.
- iOS native/CI/TestFlight: **blocked** on Windows/no macOS signing.
