# Afterglow

A free player for Mac and Linux, for whatever you already have on. Spotify, Apple Music or a browser tab keeps playing the sound, and Afterglow puts the cover, the light and the lyrics on your screen.

[**Download for Mac**](https://github.com/Pranshu640/afterglow/releases/latest/download/Afterglow.dmg) · [**Download for Linux**](https://github.com/Pranshu640/afterglow/releases/latest/download/Afterglow-x86_64.AppImage) · [Releases](https://github.com/Pranshu640/afterglow/releases)

[![Afterglow showing Dracula by Tame Impala word by word](docs/media/dracula.jpg)](https://pranshu640.github.io/afterglow/)

| | Mac | Linux |
| --- | --- | --- |
| Needs | macOS 15 or later, Apple silicon or Intel | 64-bit Intel or AMD, with glibc 2.35 or later: Ubuntu 22.04, Debian 12, Fedora 36 and later, Arch, openSUSE Tumbleweed |
| Download | Disk image, signed and notarized by Apple | AppImage, a `.tar.gz` with the same files, or an Arch package on the [releases page](https://github.com/Pranshu640/afterglow/releases/latest) |
| Follows | The Now Playing session macOS selects | Players that offer MPRIS media controls, such as Spotify, VLC, Firefox and Chromium browsers |
| Match lyrics to the singer | macOS 26 or later | Not yet. Lyrics keep the times they came with |
| Controls on the lock screen | Optional | No. Most desktops show their own |
| Everything else | Eight lyric styles, cover effects, edge lighting, floating player, lyrics over video | The same |

There is no account, trial or paid tier. The Linux app is new in 2.1, and is a native Qt app rather than the Mac app in a wrapper. It is rough in places and has only been tested on virtual displays, so [help is welcome](#help-make-it-better).

## On Linux

1. Download the AppImage, allow it to run (**Properties → Executable as Program**, or `chmod +x Afterglow-x86_64.AppImage`) and open it. If your system can’t start AppImages, run it with `--appimage-extract-and-run`, or unpack the `.tar.gz` and open `AppRun`.
2. Play something. Afterglow follows the player that is playing. To stay with one, choose it under **… → Players**.
3. Click the speech bubble, then **Enable Lyrics**. The style menu, the grid icon and the lightbulb work as described below.

The floating player, the lyrics over video and the glow around the display have to stay above other windows. Wayland does not let an ordinary window do that, so those three draw through XWayland, which GNOME, KDE Plasma and most other Wayland desktops include. On X11 they need a compositor, which nearly every desktop has on.

| Key | Action |
| --- | --- |
| F11 or Ctrl–F | Toggle full screen |
| Ctrl–E | Expand or collapse the cover |
| Ctrl–2 | Floating player |
| Ctrl–L / Ctrl–J | Lyrics / Playing Next |
| Space | Play or pause |
| `]` / `[` | Show lyrics 0.1 seconds later / earlier |
| Ctrl–0 | Reset this song to its original timing |
| Left / Right | Seek ten seconds |
| Ctrl–O | Open a timed lyrics file |
| Ctrl–Q | Quit |

Settings are in `~/.config/afterglow`, and found lyrics are kept in `~/.cache/afterglow`. **Live rhythm** and the volume slider use PulseAudio or PipeWire’s version of it. Building and testing the Linux app is covered in [linux/README.md](linux/README.md).

The rest of this page describes the Mac app. Styles, effects, timing and lookups behave the same on Linux unless it says otherwise.

## Getting started on a Mac

1. Open Afterglow. Start a track in Music, Spotify or YouTube Music, or play a video in your browser. **Players** in the Mac menu bar opens those services. Spotify opens in the browser if the desktop app is missing.
2. Choose the speech bubble, then click **Enable Lyrics** for the current source, or use **Open LRC** to load a UTF-8 timed text file. With timed lyrics, open the style menu at the upper right to switch between eight views. In Flow, click a line to seek. Scroll to read ahead. Automatic following resumes after four seconds. Use **… → Lyrics Timing** to adjust timing.
3. Use the green window button to enter full screen. Click the selected lyrics or list icon to hide that pane. Click the picture-in-picture icon at the bottom right to open the always-on-top mini player. Drag its background to move it. The waveform menu bar icon brings Afterglow back after you close its windows.
4. To display controls while locked, turn on **Show Controls on Lock Screen** in the waveform menu. This is off by default. Anyone at the Mac may then see media details, including lyrics, and use the controls. The compact panel does not handle login, unlock your Mac or replace the system Lock Screen. macOS may suppress it. The panel only appears while the app is running and a session is present.

| Key | Action |
| --- | --- |
| Control–Command–F | Toggle full screen |
| Command–E | Expand or collapse the cover |
| Command–1 / Command–2 | Main / floating player |
| Command–L / Command–J | Lyrics / Playing Next |
| Space | Play or pause from the main window |
| `]` or Command–`]` | Show lyrics 0.1 seconds later when they are ahead of the singer |
| `[` or Command–`[` | Show lyrics 0.1 seconds earlier when they lag behind |
| Command–0 | Reset only this song to its original timing |
| Left / Right | Seek ten seconds |
| Command–Q | Quit and stop monitoring |

## Lighting, effects and lyrics

Open the **grid icon** at the upper right. Turn **Poster behind lyrics** on or off across all eight views, choose Original, Halftone, ASCII, Stitch or Scanlines, and adjust **Dim poster**. Your preferences persist across tracks and launches. The separate video overlay is transparent so the underlying video stays visible.

The **lightbulb** controls the edge lighting, color palette and adjustable side waveforms. Choose **Colors → From cover** to sample seven positions along each edge of the artwork. The moving highlights follow those colors around the perimeter. Choose **Custom** to set your own colors. Increase **Wave height** for longer bars or disable **Side waveforms**. **Glow around main display** extends the lights to the desktop. Reduce Motion disables travel and pulsing.

The visual tempo follows available player BPM or defaults to 112 BPM. Use **Tap tempo** several times or move the slider to set a tempo for this song. **Auto** clears that override. The moving bars are decorative by default.

**Live rhythm for this app** is optional and off on launch. It uses macOS ScreenCaptureKit with audio output only. The first use may require permission in Privacy & Security. This feature processes the current application's output locally, potentially including other tabs in the same browser. It does not capture microphone or screen frames, write an audio recording, or upload audio. It stops on a source app change, screen lock or quit. The live level adjusts the size of the waves, and onset intervals provide a tempo estimate after several seconds. Irregular rhythms or protected streams can yield an inaccurate estimate or no usable signal. Manual tempo remains available.

### Singing along

Afterglow starts at the timestamps in the lyrics. While the main player is focused, tap **]** if the words appear too soon or **[** if they appear too late. Each tap moves the lyrics by 0.1 seconds and shows the total correction. The song keeps playing. The Mac **Lyrics Timing** menu also lists the shortcuts. **… → Lyrics Timing** adds half-second adjustments.

Afterglow saves adjustments locally using the source app, title and artist, so a video can have a different offset from a studio track in another player. The same metadata in the same player shares an offset. An untitled track gets a temporary correction. Press **Command–0** to clear the current correction. The old global lead no longer applies.

During instrumental breaks the last words stay visible. Before the first word, animated styles show only the chosen background. On instrumental tracks, Flow centers the sleeve. Standard line timing is approximate between lyric lines.

### Lyric styles

Press **⌘L** or click the speech bubble. With timed lyrics, click the current style name in the upper right to see all eight choices. The player remembers the selected style. During playback, the controls fade after about three seconds in the seven animated views. Move the pointer over the window to reveal them. Reduce Motion disables the zooming word transitions, animated lighting and lyric sweep.

| Style | Behavior |
| --- | --- |
| Flow | Scroll through lines next to the cover. Each word fills and lifts as it is sung. |
| Bloom | Whole lines across several rows. Each word comes up into focus, and finished lines drift back. |
| Rush | Upcoming words move forward and the outgoing one expands past the bottom edge. |
| Fisheye | Phrases roll over a drum under a convex lens, with the rows before and after in view. |
| Messages | Alternating bubbles grow as the words arrive. Sides follow line order, regardless of vocalist. |
| Constellation | Word stars connect into clusters. Click a star to seek on supported tracks. |
| Poster | Up to four rows of mixed type build a poster, a phrase at a time. |
| Video | Preview bold text on artwork, then move it over the source app. |

For **YouTube Music video**, put the browser on the same display as Afterglow and leave the video tab selected. In Afterglow choose **Video → Overlay on video**. The browser stays in control of playback. The words pass clicks through and hide when you switch to another app. The overlay follows a whole application, so it can appear over other tabs in that browser. Use the waveform menu → **Stop Video Lyrics** or click Afterglow in the Dock to return. This feature neither captures the screen nor downloads the video.

Enhanced LRC files provide word timestamps. With standard timed lines, Afterglow estimates each word from its syllables and the pace of the song, then corrects it by listening. Adjust the offset in Settings to compensate for a consistent delay. If only plain text is available, the lyrics stay scrollable. Import a timed file to enable animated styles.

## Cover art

Click the artwork to move between the immersive and compact views. The expanded view uses the original cover in the center with mirrored and softened sides. Choose **Settings → Cover Art** to check the current pixel dimensions, visit the matched release, or switch off online artwork. A matched image may take a few seconds to appear.

**Find HD Covers on Apple Music** is enabled by default. For small square artwork on Apple Music, Spotify, and songs with album metadata from other players, Afterglow sends the song title, album and primary artist to [Apple’s catalog](https://performance-partners.apple.com/search-api). It compares thumbnails with the source artwork locally before accepting a larger version. It requests up to 1600 × 1600 pixels. The image cache holds up to three matches in memory. If the catalog doesn’t list the song, the cover of its album is used. Unmatched covers and offline playback use the original image, enlarged with a soft focus when it is smaller than 300 pixels. Wide video thumbnails use the original image. No audio is sent or retrieved.

## What depends on the source

- Check the Now Playing panel in Control Center first. A browser tab that does not publish a media session cannot be controlled here. Resume playback in the intended tab, then choose **Reconnect** from the waveform menu if needed.
- Some sites send a browser name, video thumbnail, or channel instead of album details. The built-in view displays artwork. To watch video, use the overlay described above.
- Skip buttons become 15-second jumps when the player supports seeking but has no track commands. Some players ignore remote commands even when they advertise support. Unavailable shuffle and repeat controls are hidden. Shuffle, repeat and upcoming titles depend on the source. Playing Next shows a read-only snapshot, and links back to the active player if that snapshot contains no upcoming tracks.
- The speaker slider changes Mac output volume. Click the speaker at the bottom right to reveal the volume slider and output picker. The picker changes the Mac's default audio device. Some digital outputs have their own volume controls.
- The star saves a title and artist locally in the Favorites menu. It does not modify the original library. Imported lyrics are held in memory for this session.
- **Match Lyrics to the Singer** (macOS 26 or later) is on when lyrics are on. Afterglow listens to the current player’s sound, recognizes the words with Apple’s on-device speech model and moves each lyric to where it is sung. macOS asks for permission to record system audio the first time. The last 26 seconds stay in memory and are never saved or sent. Only the word times are kept, in `~/Library/Application Support/Afterglow/Timing`, so the next play is right from the first line. The first play of a song is corrected as it goes. Apple may download a speech model for the language of the song. Turn it off in the **…** menu.
- Online lyrics are opt-in per application. A browser setting covers all of that browser's media sessions, including videos. When enabled, title and artist search terms are sent to [LRCLIB](https://lrclib.net/docs). The service may have plain text, a different recording, or no result. Disable automatic lookup under **Settings**. When a hand-timed version exists in the open [AMLL database](https://github.com/amll-dev/amll-ttml-db), Afterglow downloads its index and that song’s file from GitHub. Lyrics lookup sends no audio.

## Help make it better

The Linux app is young, and most of what it needs is people with real Linux screens.

- **Try it and say what happened.** [Open an issue](https://github.com/Pranshu640/afterglow/issues/new) with your distribution, desktop, Wayland or X11, the player you used, and what looked wrong. “It works on mine” is useful too.
- **Fix something.** [linux/README.md](linux/README.md) has the build, a map of the code, the tests and a list of what is missing. Fork the repository, make a branch and open a pull request against `main`. For anything large, open an issue first.
- **Package it.** There is no Flathub, AUR or ARM version yet.

Please keep real song lyrics out of issues, tests and pull requests. Made-up lines work just as well.

## Build it yourself

The two apps share one repository. The Mac app is Swift, in `Sources`. The Linux app is C++ and Qt, in `linux`, with its own port of the lyric timing rules, tested on the same cases. `VERSION` holds the Linux version and `Info.plist` the Mac one. GitHub builds both on every push. A version tag prepares a draft release with the Linux download built there. The Mac download is signed and notarized with `release.sh` on a Mac.

For Linux, see [linux/README.md](linux/README.md).

For the Mac app you need the Xcode command line tools. Afterglow is built with the macOS 27 version. Nothing else is downloaded.

```bash
./build.sh
open build/Afterglow.app
```

The result is a universal app with an ad hoc signature, which is enough to run it on your own Mac. To sign for distribution, pass a Developer ID identity. `ARCHS` limits the build to one architecture.

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./build.sh
```

`./release.sh` does the same and packs a signed `build/Afterglow.dmg`. If `NOTARY_PROFILE` names a notarytool keychain profile, it also notarizes and staples the disk image.

### Checks

Everything is written to `build/qa`.

| Command | What it does |
| --- | --- |
| `bash Tests/checks.sh` | Model checks for tracks, lyrics, timing and tempo |
| `bash Tests/timing.sh songs.json` | Scores word timing against hand-timed songs |
| `bash Tests/smooth.sh Bloom` | How evenly words move, at full speed |
| `bash Tests/load.sh "MODE=Rush"` | Screen, app and memory use of one style |
| `bash Tests/echoes.sh songs.json` | Repeated words and backing singers, on hand-timed songs |
| `bash Tests/gallery.sh` | Renders all eight lyric styles, then checks the overlay and mini player lifecycle |
| `bash Tests/preview.sh` | Builds a separate test app and checks transport commands against a mock. It reads the live session but never controls it. Its captures include the title and artwork of whatever is playing |
| `bash Tests/benchmark.sh` | Process CPU for the artwork view and four lyric styles, excluding WindowServer and GPU |
| `bash Tests/covers.sh title artist album seconds cover.jpg` | Looks up a larger cover for a small one, as the player does |
| `bash Tests/clip.sh spec.json` | Records the real interface frame by frame on a slowed clock, as used for the website |

## How it reads the current song

The media bridge includes [MediaRemote Adapter](https://github.com/ungive/mediaremote-adapter/tree/9e9dcbe4f05e322a35e818c256b3e960c3a74f28), with a queue command added in `Sources/Queue.m`. It uses the system Perl runtime and Apple's private MediaRemote framework, so a macOS update can break it. That is also why Afterglow is not on the Mac App Store.

## License

The code is under the [MIT license](LICENSE). Some bundled material has its own terms:

- The Linux app includes the Inter and Source Serif 4 typefaces under the SIL Open Font License and Phosphor icons under the MIT license, all in `linux/assets`. Its download also carries [Qt](https://www.qt.io) under the LGPL version 3, as separate libraries you can replace.
- MediaRemote Adapter is under the BSD 3-Clause license in [Vendor/LICENSE](Vendor/LICENSE).
- The website and trailer are screen recordings of the app playing "Borderline", "Loser", "Dracula" and "The Less I Know The Better" by Tame Impala and "BIRDS OF A FEATHER" by Billie Eilish. The songs and covers belong to their artists and are not covered by the MIT license.

Afterglow is an independent project and is not affiliated with Apple, Spotify, YouTube or The Qt Company.
