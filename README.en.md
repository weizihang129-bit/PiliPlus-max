<div align="center">
    <img width="180" height="180" src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png">
</div>

<div align="center">
    <h1>PiliPlus max</h1>
</div>

<div align="center">

[中文](README.md) | English

![GitHub repo size](https://img.shields.io/github/repo-size/weizihang129-bit/PiliPlus-max)
![GitHub Repo stars](https://img.shields.io/github/stars/weizihang129-bit/PiliPlus-max)
![GitHub last commit](https://img.shields.io/github/last-commit/weizihang129-bit/PiliPlus-max)
![License](https://img.shields.io/badge/license-GPL--3.0-blue)

**Current version: `2.2.2.102-pre3` (versionCode 2026120802)** · upstream baseline `tag 2.2.1`

</div>

<div align="center">
    <p>A third-party bilibili client built with Flutter, forked from <a href="https://github.com/bggRGjQaUbCoE/PiliPlus">PiliPlus</a></p>

<img src="assets/screenshots/510shots_so.png" width="32%" alt="Search" />
<img src="assets/screenshots/174shots_so.png" width="32%" alt="Video detail and comments" />
<img src="assets/screenshots/850shots_so.png" width="32%" alt="Media library" />
<br/>
<img src="assets/screenshots/main_screen.png" width="96%" alt="Home / Dynamics / Media library" />
<br/>
    <p>The UI follows the upstream 2.2.1 design language; modules changed in this fork are listed below.</p>
</div>

<br/>

## Supported platforms

- [x] Android (universal APK, armv7 + arm64 in one; `applicationId = com.example.piliplus.max`, installs alongside official PiliPlus)
- [x] Windows (x64, executable `PiliPlus max.exe`)
- [ ] iOS (code present, never built or verified)
- [ ] Pad (same)
- [ ] Linux (same)

Upstream keeps code paths for five platforms; **this repository only builds and verifies the first two**, and promises nothing for the rest. Builds are signed with the Android debug key, so they cannot overwrite the official app — uninstall any older package with the same `applicationId` first.

## What this fork changes

Five areas: blocking and filtering, dynamics notifications, ranking feeds, AI summaries, and the playback window plus UI interaction. Everything else is upstream.

### Blocking and filtering

- [x] Keyword rules support both plain text and regular expressions; a regex is compiled once before saving, so a bad pattern never breaks a page
- [x] A single blocking settings page gathers 19 switches that used to be scattered over 5 sections (recommend feed 8 / comments 6 / dynamics 2 / danmaku 2 / blocklist 1), and each original section keeps one link row
- [x] The comment level filter blocks whenever the user level cannot be resolved — less content rather than leaked content
- [x] Danmaku blocking uses capsule chips: tap to delete, long-press to edit, add from a full-width bar
- [x] Popular and ranking feeds only return a second-level category name with no tags, so keyword filtering fetches video tags again (`?bvid=`; `aid` no longer works), 8 requests in flight
- [x] Site-wide blocking: rules from the title and category libraries can be merged into one global rule set that applies to recommend, popular, rankings, related videos, weekly must-watch, must-watch-on-entry, search, creator submissions and dynamics; it outranks the "followed creators are exempt" rule, and the input turns red with a "全站" badge when active
- [x] Search filtering parses the missing fields: `SearchVideoItemModel` now reads `tag` and the category name (`typename` / `tname` as fallback), so general and video search check title, category and tag alike
- [x] Configuration migration: all existing storage keys are reused, so upgrades keep old settings and migrate to the new rule format on first read
- [x] Regex entries are normalized on save and validation (trim plus stripping a `/.../` wrapper), and old data is normalized on read; importing an archive/settings or restoring from WebDAV rebuilds runtime filters and thresholds immediately without a restart; the long-press "add to filter" action now writes to the new rule store

### Dynamics notifications (tab badge / avatar dot / sidebar dots)

- [x] The counted quantity is "new videos not refreshed yet": the server dot does not distinguish videos from image posts and `update_num` is always 0, so the app records the last seen video dynamic ID locally and pages until it reaches it
- [x] Three display modes: number, plain dot, hidden — applied immediately
- [x] Toggling "count videos only" recomputes immediately with the new rule, without waiting for the periodic refresh or a tab switch
- [x] Scope can be narrowed: with "only count followed creators in the sidebar and favourites" enabled, only that batch (the endpoint returns 50 at a time) plus the favourites group is counted; disabled, it fills in every followed creator with unread items
- [x] When the count cannot be computed the previous value is **kept**; it never falls back to the larger server number
- [x] Sidebar gap filling and ordering: unread creators missing from the sidebar list are moved to the front; ordering uses a two-pass stable partition, so clearing a dot does not reshuffle rows
- [x] Tab badge, avatar dot and sidebar dots share one source, so a single filter narrows all three and avoids "a number in the tab but no dot in the sidebar"

### Ranking and recommend filtering

- [x] Recommend, popular and ranking feeds share one matching implementation
- [x] Tag lookups use `?bvid=` instead of the retired `aid`
- [x] No extra fetching inside the recommend list callback: its trailing unconditional `page++` collides with pagination and produces duplicates

### Local AI summary fallback

- [x] The official `view/conclusion/get` covers roughly 20% of videos; the rest falls back through four levels
- [x] Order: local cache (`aiSum:<bvid>_<cid>`) → the `model_result.subtitle` embedded in the official response → the player's own `ai-zh` subtitle track → download the lowest-bitrate audio track, transcribe, then summarise through an OpenAI-compatible endpoint
- [x] If the official request fails (timeout / offline) while the local fallback is enabled with a key, the subtitle / transcription path still runs instead of stopping at "fetch failed"
- [x] Audio tracks are probed one by one: `baseUrl` and `backupUrl[0]` mostly return 404 (mcdn and edge mirrors), and only the mirror object storage answers 206; the smallest track is `id=30216` at 64 kbps, about 14 MB for 30 minutes
- [x] Settings: master switch, endpoint, API key, summary model, transcription model, Wi-Fi only, test connection, clear cache — **all off by default**, so behaviour matches upstream until enabled
- [x] Layered fallback messages for long videos without subtitles, a missing API key, and mobile networks; failures are never silent
- [x] The AI summary tab can be shown on demand: by default it stays as upstream; when enabled it appears only after tapping the AI icon or opening the tab, the flag lives with the video detail controller, and tapping the icon does not trigger a second request

### UI interaction (pull-to-refresh animations)

- [x] 11 custom pull-to-refresh animations (default ring plus A–F / H–K / random), all drawn with `CustomPainter`, no third-party dependency
- [x] Settings → Extra settings → "Pull-to-refresh animation" picks one with an instant preview; the indicator settles over 420 ms when refresh completes
- [x] The glow is blurred in `glowColor` underneath a sharp body; bright neon styles get a 49 dp dark glass disc so they stay readable on light pages and covers
- [x] The settings preview is enlarged to 176 dp, follows the current theme, and replays when the style changes

### Windows desktop split layout

- [x] The video detail page on Windows always uses the upstream desktop split layout: player plus intro, follow and action bar on the left (with the hand-drawn double-coin icon), and Related / Comments / AI summary / Playlist on the right; tapping any video card opens it inside the window instead of the old portrait layout that let the video fill the whole window

### Windows zip update

- [x] Drop a project release zip anywhere on the app window (home, video page, settings, etc.) to start the update flow automatically: verify package integrity and version → extract to staging → quit, replace and relaunch; no need to open the settings page first
- [x] Non-zip drops only show a hint and change nothing; corrupt, same-version or older packages are rejected with a reason and leave the app and user data untouched; if replacement fails, the updater tries to restore the previous version. Starting with 2.2.1.91, it keeps a backup if the new process does not confirm its first frame
- [x] The updater child process switches its working directory to the system temp folder so the old install folder is never locked as a current directory during backup; replacement retries for up to 20 seconds
- [x] Update packages carry an RSA-3072 signed manifest (`update_manifest.json` + `update_manifest.sig`): the app verifies it with its embedded public key, rechecks every file's SHA-256 and the exe version, and rejects missing/forged signatures, mismatched manifests or old unsigned packages (2.2.1.82)

### Mini window (native)

- [x] A system overlay window, not an in-app layer; it stays on screen after pressing Home, can be dragged, snaps to edges and resizes by pinching
- [x] Controls: close at the top left, back to the player at the top right, and a row of −15 s / play-pause / +15 s under the video area with a thin progress line along its bottom edge
- [x] The info bar shows "up next" with the following episode title and a button to switch; controls and info bar auto-hide and reappear on tap
- [x] Stream URLs are passed through **verbatim** (`url` and `backupUrl`) and probed natively: the `os=mcdn` PCDN candidates in playurl return 404, and swapping the host returns 403 because signatures are bound to the original host
- [x] Requesting `fnval=1` yields a single MP4 with audio and video muxed (720p, `qn=64`), so the native player needs no stream merging
- [x] Single hand-off on return: the overlay is closed and its native player released synchronously first; tapping the overlay jumps to the video page at that position, any other way back resumes the in-app player in place from the overlay progress, so audio never doubles
- [x] Tapping the overlay returns to a single video page: the cold-start pending jump and the foreground hand-off are deduplicated, so identical pages never stack

### Theme skins

- [x] 12 full skins (**each ships both a light and a dark form**): Home, Dynamics and Mine pages plus pull-to-refresh are restyled as one set — Home (re-cropped header artwork with negative space, outlined + shadowed capsule search bar, round trays behind the bell/avatar, theme-coloured pill tab indicator, card-styled feed), Dynamics (header artwork, rule-based tab bar, "+" button tray, card-styled feed, skinned UP panel), Mine (full-bleed header artwork, accent avatar ring, experience bar, card-styled stats/shortcuts/favourites, translucent capsule tray and text shadows in the header action area) and bottom-bar artwork with 3 round icons cropped from the artwork; picking a skin in Settings → Theme Skins selects its light and dark forms together — the light form applies in light mode and the dark form in dark mode, and list cards / previews follow the current mode; go back to "Default" to restore your own theme colour settings
- [x] Header / bottom-bar artwork is re-cropped per skin at the original aspect ratio and fills edge to edge: 6 header images per skin (Home / Dynamics / Mine + bottom bar, one set each for light and dark); every crop was checked for composition and character framing, with no faded or blurred side patches to pad the edges
- [x] Pull-to-refresh skin link: while a skin is active, pull-to-refresh switches to that skin's own motif animation (12 Canvas-drawn motifs with a dual progress ring; milky glass tray in the light form, dark tray + accent ring in the dark form), shown as a take-over preview on the refresh-animation settings page; returning to "Default" restores the original 11 styles
- [x] Artwork comes from high-rated Pixiv daily-ranking illustrations (2026-12-10 ~ 12-15), only cropped / scaled / colour-tinted / colour-sampled without altering the original works; each skin lists its illust_id, ranking date and position; copyright belongs to the original artists and is for personal use only
- [x] **Video covers are untouched**: skins only change the UI shell (card radius/colour/outline/shadow, never the cover image) — video cards always show each video's own cover; artwork on cards in the preview mock-ups is placeholder only
- [x] Light / dark dual forms: every skin carries its own light and dark palette, header artwork and bottom bar (plain light form + `_dark` form); the same skin uses its light form in light mode and its dark form in dark mode. "Appearance → Theme mode" (light / dark / follow system) can be switched at any time; with "follow system" the skin follows the system brightness between its two forms
- [x] Original artwork in the current format & full-bleed bottom bar (2.2.1.68): for Marisa, Erii and Kurumi (skins that originally shipped only dark artwork), the light form now uses the skin's original artwork directly (no recolouring), converted to the 2.2.1.68 format (slot crop + light gradient scrim); for 2B the Home header uses the original artwork while Dynamics / Mine / bottom bar keep the light-artwork versions; all 12 skins × light / dark bottom-bar artwork is a 1242×329 full-bleed strip (top edge fades only, bottom edge reaches the screen bottom), so no gradient gap or blank strip appears below the three nav buttons
- [x] Daily rotation: rotates through the skins once a day (both light and dark forms of all 12 skins work)
- [x] Polish: readability safety zones in the top corners behind the status bar, seamless fades into the page background at the header/tab-bar and bottom-bar edges, accent ring inside bottom-bar icons, light grain to avoid banding; graceful fallback when an asset is missing
- [x] Page-header / bottom-bar artwork is shown on phones in portrait (bottom navigation); on wide Windows desktop layouts with the side rail only the colour palette is applied

### Fixes

- [x] Switching creators quickly keeps the newest feed and unread count. Pagination stops when the cursor stalls.
- [x] Android mini player returns the playhead and episode details in a format Flutter can decode. A failed launch leaves the current player open.
- [x] Windows restores the window on monitors to the left or above the primary display. Startup cleanup leaves neighboring folders alone.
- [x] AI audio probes stop after receiving data. Downloads stop if the audio exceeds 50 MiB.

- [x] Reply counts: the list `count` is always too high, so the detail page `root.count` is used and deleted replies are subtracted from the displayed number
- [x] Pinned dynamics: the dynamics page and creator pages share one ordering implementation, so both behave the same
- [x] Timestamp-jump helper: defaults to `https://bsb.prts.cc`; a trailing `/` in the address produces `//api` and breaks it
- [x] Launcher icon: adaptive icons on Android 13+ are pinned to a white background so Material You cannot tint it grey
- [x] Security hardening (2.2.1.82): HTTP clients no longer skip TLS certificate checks when a proxy is enabled; WebView/Geetest accept only http/https, disable file/content access and mixed content and enable Safe Browsing; the third-party comment anti-fraud request sends only 4 login cookies, is skipped without a login session and falls back to the built-in check on failure, with a confirmation dialog before enabling; the Android document provider blocks path traversal and out-of-root symlinks; deep links use exact host matching with malformed-input protection; mini-window probing uses a generation guard against races

## Features

The following capabilities come from upstream and are unchanged in this repository; this is an overview only (the full list lives upstream).

- [x] Video playback
  - [x] Double-tap to seek, double-tap to play or pause, long-press for 2x speed
  - [x] Vertical gesture for brightness and volume, horizontal for seeking, swipe up for fullscreen and down to exit
  - [x] Quality, audio quality and decoder selection, aspect ratio and auto-fullscreen
  - [x] Danmaku, subtitles, resume position, highlight progress bar, SponsorBlock
- [x] Anime and live
  - [x] Anime list, episode switching, skip opening and ending, follow status
  - [x] Live categories, live danmaku, SuperChat, danmaku emoji
- [x] Users
  - [x] Followers, following and blocklist, following groups
  - [x] Profile pages, dynamics, submissions, favourites
  - [x] Watch history, watch later, offline caching
- [x] Dynamics and comments
  - [x] All / video / anime tabs, repost, edit, topics, polls
  - [x] Nested comment threads, sorting by heat or time, downvote, image comments, reporting
- [x] Search
  - [x] Trending searches, history, default query
  - [x] Video, anime, live room and user search, sorting and duration filters
- [x] Messages
  - [x] Image messages, delete / pin / recall, collapsed messages
  - [x] Share videos, anime, dynamics, articles and live rooms into messages
- [x] Settings and others
  - [x] Theme (light / dark / system), Material You, high refresh rate, haptics
  - [x] Picture-in-picture, DLNA casting, super resolution, WebDAV backup and restore
  - [x] Multiple accounts, guest mode, incognito mode

## Download

**This repository publishes no releases and has no public download link.** Upstream releases belong to the upstream project and are unrelated to this fork. To install, build from source:

```bash
bash tools/bump-version.sh          # bump version, syncs android / pubspec / pili_release.json
bash tools/build-apk-universal.sh   # universal APK, about 8–10 minutes
flutter build windows --release     # close any running instance first
python tools/pack-win.py            # package the zip
```

Requirements: Flutter 3.47.9, JDK 17+, Android SDK build-tools 35+, Visual Studio C++ toolchain.

Packaging Windows builds requires your own RSA private key in the `PILIPLUS_UPDATE_KEY` environment variable (path to the PEM file), plus `PILIPLUS_OPENSSL` if openssl is not on PATH; the pack script refuses to build without them.

`pili_release.json` is not committed, so a fresh clone lacks it; running `tools/bump-version.sh` once generates it, and builds must pass `--dart-define-from-file=pili_release.json`.

## Known limitations

- Sending audio directly to a third-party transcription service only works with some providers; failures surface a fallback message instead of failing silently
- A dynamics dot reappears after pull-to-refresh once opened — the server exposes no read state
- Edge snapping of the mini window depends on system overlay permission and may be restricted on some vendor ROMs
- No build artefacts exist for platforms other than Android and Windows

<br/>

## Disclaimer

This project is an individually developed third-party open-source client for learning, research and technical exchange only. It is **not affiliated with bilibili** in any way. All APIs come from publicly accessible endpoints of third-party platforms; the project does not host or distribute any video or audio content and provides no cracking or bypass of paid/membership restrictions. Please support the official service and use the official client.

Use of this project may put your account at risk. You must comply with the laws of the People's Republic of China and platform rules, and must not use it for commercial or unlawful purposes. Please read the full terms (non-official statement, intellectual property, open-source compliance, personal information, AI-generated content labelling, minors, infringement notices, limitation of liability and governing law): **[完整免责声明 DISCLAIMER.md](DISCLAIMER.md)** (Chinese, authoritative) / [English translation DISCLAIMER.en.md](DISCLAIMER.en.md).

Upstream and this fork are both **GPL-3.0**: the root `LICENSE` comes from upstream unchanged; redistributions must stay open and keep the upstream copyright notices. UI and interaction design remain the work of the upstream authors; new code in this fork is released under the same licence.

Thanks to the original author: [guozhigq/pilipala](https://github.com/guozhigq/pilipala)
Thanks to the upstream authors: [orz12/PiliPalaX](https://github.com/orz12/PiliPalaX) and [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)

<br/>

<br/>

## Acknowledgements

- [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)
- [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)
- [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer)
- [media-kit](https://github.com/media-kit/media-kit)
- [dio](https://pub.dev/packages/dio)
- and more

<br/>
<br/>
<br/>

## Star History

<a href="https://star-history.dera.page/#weizihang129-bit/PiliPlus-max&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://star-history.dera.page/svg?repos=weizihang129-bit/PiliPlus-max&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://star-history.dera.page/svg?repos=weizihang129-bit/PiliPlus-max&type=Date" />
   <img alt="Star History Chart" src="https://star-history.dera.page/svg?repos=weizihang129-bit/PiliPlus-max&type=Date" />
 </picture>
</a>
