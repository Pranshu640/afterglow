#pragma once
class QCommandLineParser;
class App;
class Player;

// Records the real interface frame by frame on a clock moved by hand, so a slow
// computer still gives an even recording. Only in builds with AFTERGLOW_QA.
// afterglow --record spec.json
//   {"lrc": "song.lrc", "cover": "cover.jpg", "title": "", "artist": "", "duration": 200,
//    "size": [1280, 832], "scale": 1, "fps": 60, "out": "clip.mp4",
//    "scenes": [{"page": "lyrics", "style": "Bloom", "from": 12, "seconds": 4, "immersed": true, "still": "bloom.png"}]}
namespace Record {
void options(QCommandLineParser& args);
bool run(const QCommandLineParser& args, App& app, Player& player);
}
