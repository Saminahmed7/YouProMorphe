# YouPro Morphe

Auto-updating **YouPro** wrapper for **SideStore / AltStore** on iOS and iPadOS.

It keeps **upstream YouPro** as the core (so player compatibility, ad blocking, background playback, and downloads stay up to date with official YouTube releases), while layering a lightweight, runtime-safe companion tweak (**`YouMorphe`**) on top.

## What It Fixes & Adds

- **Auto-fullscreen fix (ON by default):** Blocks automatic fullscreen jumps when a new video starts playing within a configurable guard window (default `2.5s`), while keeping manual fullscreen button taps and rotating to landscape working normally.
- **Per-video quality fix (ON by default):** Restores YouTube's classic resolution list (`2160p60`, `1440p60`, `1080p`, `720p`, etc.) instead of the general quality preference menu, plus adds a direct **Current Video Quality** fallback picker inside **Morphe Settings → Video & Playback** that applies strictly to the currently playing video.
- **iPadOS Liquid Glass channel tab / Playlists touch fix (ON by default):** Sets `UIDesignRequiresCompatibility = true` in `Info.plist` during repackaging (opt-out toggle `disable_liquid_glass` in GitHub Actions) **and** adds a runtime `UICollectionView` hit-test fix so tapping channel tabs like **Playlists** never falls through to the video underneath.
- **Removes raw "A/B" (`YTABConfig`) clutter:** The build pipeline strips `YTABConfig.dylib`, `YTABC.bundle`, and their Mach-O load commands cleanly — and `YouMorphe` also hides section `404` at runtime if an IPA still contains it.
- **Morphe-style Settings screen:** Tap **Settings → Morphe Settings** in YouTube for:
  - Plain-English categories: **Player**, **Video & Playback**, **Shorts**, **Feed & Layout**, **A/B Experiments**, **Miscellaneous**.
  - Short descriptions under every toggle.
  - Built-in **Search bar**.
  - **Curated A/B Features** (3-state: `App Default` / `Force ON` / `Force OFF`) with automatic version-compatibility detection — missing flags gracefully show `N/A` instead of crashing.
  - **Custom Flag Override** dialog (`+`) if you ever want to override a single `YTColdConfig.*` / `YTHotConfig.*` / `YTGlobalConfig.*` flag without re-enabling raw `YTABConfig`.
  - **Export / Import Settings** via JSON clipboard backup + **Reset All YouMorphe Settings**.
  - **Diagnostics & Fullscreen Call Log** showing the exact YouTube version, bundled `.dylib`s, curated flag availability, and fullscreen trigger calls (for easy debugging if a future upstream YouPro update changes behavior).
- **Automatic upstream updates:** GitHub Actions checks `mrdrvt99/Altstore-Repository/main/youpro.json` daily, rebuilds whenever upstream YouPro updates (or when you change `tweak/`), publishes a GitHub Release, and updates `source.json` (keeping up to 5 rolling versions so you can roll back in SideStore).

## Setup (5 minutes, no Mac required)

1. Create a **new GitHub repository** (public is easiest for SideStore to read `source.json` and Releases directly).
2. Push this folder (`f:\YouPro`) to the `main` branch.
3. In GitHub → **Settings → Actions → General → Workflow permissions**, select **Read and write permissions**.
4. Open the **Actions** tab → **Build & Auto-Update YouPro Morphe** → **Run workflow** (leave defaults and click **Run workflow**).
   - It compiles `YouMorphe.deb` on `macos-latest` using Theos.
   - Downloads the latest upstream YouPro `.ipa` (e.g. `21.51.1` for iOS 17+, or set `min_os` to `16.0` for older iOS).
   - Strips `YTABConfig.dylib` + `YTABC.bundle` cleanly.
   - Injects `YouMorphe.deb` via `cyan`.
   - Publishes the new `.ipa` to **Releases** and updates `source.json`.
5. In **SideStore** → **Sources** → add:
   ```text
   https://raw.githubusercontent.com/Saminahmed7/YouProMorphe/main/source.json
   ```
6. Install **YouPro Morphe** from SideStore. Future updates appear automatically when upstream YouPro updates.

## Troubleshooting Auto-Fullscreen on Future Updates

If a future YouTube/YouPro update finds a new way to trigger auto-fullscreen:
1. Open **YouTube → Settings → Morphe Settings → Miscellaneous**.
2. Turn ON **Log Fullscreen Trigger Calls**.
3. Reproduce the auto-fullscreen once.
4. Open **Diagnostics & Fullscreen Log** → tap **Copy** to see the exact selector & timing.

## Project Structure

- `tweak/` — `YouMorphe` Objective-C / Logos companion tweak (`Makefile`, `control`, `YouMorphePrefs.*`, `YouMorpheSettingsViewController.*`, `Tweak.x`).
- `scripts/repackage.py` — Upstream checker, Mach-O/bundle stripper (`lief`), `cyan` injector, and SideStore `source.json` generator.
- `.github/workflows/build-and-update.yml` — Daily GitHub Actions build & release workflow.
- `source.json` — SideStore / AltStore v2 feed (auto-updated by CI).
- `state/last_upstream.json` — Tracks last packaged upstream release.

## Notes

- **YouTube 21.34.3+** upstream builds require **iOS / iPadOS 17+**. If you're on iOS 16, run the workflow manually with `min_os: 16.0`.
- `YouMorphe` never modifies or replaces YouPro's own settings menu, and leaves untouched A/B flags completely native for stability across YouTube updates.
