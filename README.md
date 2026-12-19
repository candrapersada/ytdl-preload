# ytdl_preload (Enhanced Edition)

An `mpv` Lua script that seamlessly preloads the next video in your playlist using `yt-dlp` while you watch the current one. This enhanced version adds full support for **multi-audio / multi-video streams**, **instant local cache reuse**, **Windows file-overwrite safety**, and **configurable single-process vs. parallel downloads**.

---

## Features

* **Background Preloading:** Automatically fetches and prepares the next playlist entry (`playlist-pos + 1`, including looped playlists) in the background.
* **Instant Cache Reuse (Zero Re-download):** Checks your local cache folder by video ID and title before fetching or downloading. Previously preloaded videos replay immediately without using bandwidth.
* **Multi-Audio & Multi-Video Support:** Seamlessly handles `--audio-multistreams` and `--video-multistreams` by merging all selected tracks into a single `.mkv` container via `ffmpeg`.
* **Flexible Download Modes (`single_download`):**
  * `no` *(default)*: Downloads video (`.mkv`) and audio (`.mka`) in two parallel `yt-dlp` processes for maximum speed, automatically falling back to single-process merging when multistreams are detected.
  * `yes`: Always uses a single `yt-dlp` process to download and mux video and audio sequentially into one `.mkv` file.
* **Windows Safe Overwrites:** Automatically cleans up leftover `.temp` files and passes `--force-overwrites` to prevent `FileExistsError: [WinError 183]` during `ffmpeg` remuxing on Windows.
* **Playlist Expansion, Chapters & Subtitles:** Expands playlist URLs inline, preserves chapter markers, and automatically attaches downloaded subtitle tracks (`.vtt`, `.srt`, `.ass`, `.ssa`, `.lrc`).

---

## Requirements

* **[mpv](https://mpv.io/)**
* **[yt-dlp](https://github.com/yt-dlp/yt-dlp)** (available in your system `PATH` or configured via `ytdl_hook`)
* **[ffmpeg](https://ffmpeg.org/)** (required for remuxing and merging multi-stream audio/video tracks)

---

## Installation

1. Copy **`ytdl_preload.lua`** into your `mpv` scripts directory:
   * **Windows:** `%APPDATA%\mpv\scripts\ytdl_preload.lua`
   * **Linux / macOS:** `~/.config/mpv/scripts/ytdl_preload.lua`
2. Copy **`ytdl_preload.conf`** into your `mpv` script-opts directory:
   * **Windows:** `%APPDATA%\mpv\script-opts\ytdl_preload.conf`
   * **Linux / macOS:** `~/.config/mpv/script-opts/ytdl_preload.conf`

---

## Configuration (`ytdl_preload.conf`)

> **Note:** Make sure lines do not have trailing whitespace. On Windows, use single backslashes (`\`) for directory paths.

### Available Options

| Option | Default | Description |
| :--- | :--- | :--- |
| `temp` | `%TEMP%` / `/tmp` | Base temporary directory used to store preloaded media. |
| `subdir` | `ytdl` | Subfolder inside `temp` (leave blank if `temp` already points to your target folder, e.g. `temp=D:\ytdl`). |
| `format` | `""` | Custom `yt-dlp` format selector overriding `mpv`'s `ytdl-format`. |
| `single_download` | `no` | `yes`: single `yt-dlp` process into one `.mkv`. `no`: parallel `.mkv` + `.mka` (auto-switches to single merge for multistreams). |
| `clear_cache_on_exit` | `no` | `all` / `yes`: delete all cached files on exit. `json`: delete only `.json` files. `no`: keep media files for reuse. |
| `clear_cache_on_startup` | `no` | `yes`: clean previously watched files on startup. `no`: retain cached files across sessions. |
| `keep_faults` | `no` | `yes`: keep failed URLs in the playlist as fallback streams. `no`: remove broken entries from the playlist. |
| `exclude_expand` | `""` | Comma-separated domains to skip automatic playlist expansion. |
| `exclude_preload` | `""` | Comma-separated domains to skip preloading entirely. |
| `url_patterns` | `^https?://,^ftps?://` | Comma-separated Lua patterns matching URLs eligible for preloading. |
| `wait_timeout` | `30` | Maximum seconds to wait for a preload to finish before aborting and falling back to the raw URL. |
| `max_duration` | `1800` | Maximum video duration in seconds eligible for preloading (`0` = unlimited). |
| `osd_notifications` | `yes` | Show On-Screen Display (OSD) status messages when preloads complete, load from cache, or fail. |
| `ytdl_opt1` .. `ytdl_opt99` | `""` | Extra CLI arguments passed directly to `yt-dlp` (split into key/value pairs on whitespace). |

### Example `ytdl_preload.conf`

```ini
temp=D:\ytdl
subdir=
keep_faults=no
clear_cache_on_exit=no
clear_cache_on_startup=no
single_download=no
exclude_expand=
exclude_preload=
url_patterns=^https?://,^ftps?://
wait_timeout=45
max_duration=1800
osd_notifications=yes

# Custom yt-dlp options
ytdl_opt1=--audio-multistreams
ytdl_opt2=--video-multistreams
ytdl_opt3=-N 5
ytdl_opt4=--postprocessor-args "Merger:-disposition:v:1 0 -disposition:a:1 0"
ytdl_opt5=--sub-langs en.*,id.*,ja.*
```

---

## Recommended `mpv.conf` Settings

To take full advantage of multi-language audio/video tracks (e.g., Japanese + Indonesian with automatic fallback) and avoid duplicate DRC audio streams, add the following to your `mpv.conf`:

```ini
# Priority: Japanese + Indonesian (video & audio) -> Japanese -> Indonesian -> Best single track (excluding DRC duplicates)
ytdl-format=bv[language^=ja]+bv[language^=id]+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]+ba[language^=id]/bv+ba[language^=ja]/bv+ba[language^=id]/bv*+ba[format_id!*=drc]/bv*+ba/b

# Preferred playback track languages
alang=ja,jpn,id,ind,en,eng
vlang=ja,jpn,id,ind,en,eng
slang=id,ind,en,eng,ja,jpn
```

---

## Key Bindings

| Key | Action | Description |
| :--- | :--- | :--- |
| **`Y`** *(Shift+y)* | `toggle_ytdl_preload` | Enable or disable preloading on the fly. |
| **`Alt+y`** | `toggle_expand_playlist` | Toggle inline playlist expansion. |
| **`Ctrl+f`** | `toggle_keep_faults` | Toggle whether failed entries remain in the playlist or get removed. |
| **`#`** *(mpv built-in)* | Cycle audio tracks | Switch between downloaded audio languages (e.g., Japanese / Indonesian). |
| **`_`** *(mpv built-in)* | Cycle video tracks | Switch between downloaded video tracks when `--video-multistreams` is active. |
