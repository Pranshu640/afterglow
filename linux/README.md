# Afterglow for Linux

A native app in C++ and Qt Quick. It follows players over MPRIS, looks up lyrics and covers like the Mac app, and draws the lyrics itself in one pass on the graphics card.

## Build it

You need CMake, Ninja, a C++20 compiler, Qt 6.4 or later and the PulseAudio client library. On Ubuntu 24.04:

```bash
sudo apt install ninja-build cmake g++ libpulse-dev libxcb1-dev libgl-dev \
  qt6-base-dev qt6-declarative-dev qt6-shadertools-dev qt6-svg-dev qt6-wayland \
  qml6-module-qtquick-controls qml6-module-qtquick-dialogs qml6-module-qtquick-window qml6-module-qtqml-workerscript
cmake -S linux -B build/linux -G Ninja
cmake --build build/linux
build/linux/afterglow
```

`linux/package.sh` also bundles Qt and packs `build/Afterglow-x86_64.tar.gz`. With `APPIMAGETOOL` set to a copy of [appimagetool](https://github.com/AppImage/appimagetool) it makes the AppImage too. The result needs the same C library as the system it was built on, or a newer one, so the release is built on Ubuntu 22.04 by [the workflow](../.github/workflows/build.yml).

On Arch, [`packaging/arch/PKGBUILD`](packaging/arch/PKGBUILD) builds and installs it as a package with `makepkg -si`.

## What it can be told

| Command | What it does |
| --- | --- |
| `afterglow` | Opens the player, or brings a running one forward |
| `afterglow --lyrics` | Opens on the lyrics |
| `afterglow --version` | Prints the version |

## Tests

| Command | What it does |
| --- | --- |
| `ctest --test-dir build/linux` | Tracks, lyrics, timing and tempo, on the cases the Mac app uses |
| `python3 linux/tests/follow.py build/linux/afterglow` | How closely it follows a pretend player through play, pause, seek and next. Needs a display and a build with `-DAFTERGLOW_QA=ON` |
| `linux/tests/starts.sh apt` | Starts the packed app on a bare system. Used in containers by the workflow, for seven distributions |
| `build/linux/lookup title artist album seconds` | Looks one song up online, and prints counts only. Needs `-DAFTERGLOW_QA=ON` |
| `afterglow --record spec.json` | Draws the real interface frame by frame into a video. Needs `-DAFTERGLOW_QA=ON` |

## What it can’t do yet

- Match the lyrics to the singer. The Mac app uses Apple’s speech model for that. Here the words keep the times from the lyrics file, estimated within a line where only lines are timed, and `[` and `]` shift them.
- Run on ARM computers. Nothing in the code prevents it, but there is no download.
- Show what plays next for players that don’t share their track list, which is most of them.
