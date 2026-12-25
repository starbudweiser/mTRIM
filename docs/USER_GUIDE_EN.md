# mTRIM user guide

Version 1.2.1, macOS 14 or later, Apple Silicon.

mTRIM removes silences, filler words and retakes from your clips, on your Mac. It then exports a timeline for Final Cut Pro, DaVinci Resolve or Premiere Pro, or an assembled video or audio file. Your original files are not modified.

## Installation

Download the archive from the [releases page](https://github.com/starbudweiser/mTRIM/releases), unzip it and put mTRIM in your Applications folder.

## Opening clips

Drag files into the window, click "Choose Files" or press ⌘O. Listed formats: MOV, MP4, MKV, MXF, ProRes, WAV, MP3, M4A.

![Start screen](img/accueil-en.png)

Sound level analysis starts as soon as a file opens.

## The main window

![Main window](img/principale-en.png)

- Left: the clip list with the share removed.
- Middle: player, transport buttons and timeline.
- Right: the Cuts, Text and Multicam tabs, then export.

## Silences

| Slider | Effect | Range (default) |
| --- | --- | --- |
| Threshold | Below this level, sound counts as silence | −52 to −24 dB (−38) |
| Min length | Shorter silences stay | 0.15 to 1.20 s (0.35) |
| Padding | Margin kept on each side of speech | 0 to 0.40 s (0.12) |

The settings apply to every open clip.

## Fillers and retakes

1. In "Cuts", pick the language: Auto, FR, EN, ES or IT.
2. Turn on the words to cut (chips) and, if you like, hesitation sounds.
3. Click "Analyze Speech".

A retake is detected when a sentence is followed, after a pause of at least 0.45 s and within 18 seconds, by one that starts the same way. The first one is cut. Transcription can miss very short hesitations.

## Review and fix

The Text tab lists the fillers and retakes that are cut. One click on a line brings the passage back, a second one cuts it again.

![Text tab](img/texte-en.png)

On the timeline, clicking a coloured area restores it or cuts it again.

| Key | Action |
| --- | --- |
| Space | Play or pause |
| S | Skip cuts during playback, on or off |
| K | Keep the cut passage under the playhead |
| X | Cut one second around the playhead |
| ← → | Previous or next frame |
| ⌘Z | Undo a cut or a restore |
| ⌘/ | Show the shortcuts |

## Multicam

![Multicam tab](img/multicam-en.png)

Open at least two files, go to "Multicam" and click "Sync Tracks". Clicking a track makes it the master, and its cuts apply to all of them. Sync looks for an offset of up to 30 seconds, within the first 5 minutes. On export, only the parts present in every track are kept.

## Export

![Export options](img/export-en.png)

| Target | File |
| --- | --- |
| FCP, Resolve | FCPXML 1.11, with optional cut markers |
| Premiere | XMEML v4 (.xml) |
| Video | H.264, HEVC, ProRes 422 or WAV (WAV for an audio clip) |

The export button (or ⌘E) suggests the clip name followed by `_mTRIM`. Direct video export covers the clip on screen and can be cancelled.

## Settings (⌘,)

![Settings](img/reglages-en.png)

- General: theme, highly readable font, text size (100 to 150%), interface size (90 to 150%, ⌥+, ⌥−, ⌥0).
- Transcription: Apple engine (default, needs speech recognition permission) or Whisper (`whisper-cli` and a GGML model, which the app can install and download, 547 MB).
- Updates: check for a new version.

The app language follows the system (French, English, Spanish, Italian).

## Privacy

Transcription and editing happen on the Mac. The network is used for updates and, when you ask, to install Whisper.

## License

MIT, © 2026 Starbudweiser. Inspired by Benjamin Code's AutoTrim, not affiliated with its authors. ffmpeg (LGPL) is bundled. [Supporting the project](https://github.com/sponsors/starbudweiser) is optional.
