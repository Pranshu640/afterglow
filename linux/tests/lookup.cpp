// Look one song up online the way the player does, and say what came back.
// Prints counts only, never the lyrics.
//   lookup title artist album seconds [small cover]
#include "../src/library.h"
#include <QGuiApplication>
#include <QTimer>
#include <cstdio>

int main(int argc, char** argv) {
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    const QStringList a = app.arguments();
    if (a.size() < 5) return 2;
    Track t;
    t.player = "spotify"; t.title = a[1]; t.artist = a[2]; t.album = a[3]; t.duration = a[4].toDouble();
    Library library;
    bool found = false;
    library.lyrics(t, [&](Library::Result r, const Song& s) {
        int words = 0;
        const Lines lines = s.timed.isEmpty() ? Line::parse(s.synced) : s.timed;
        for (const Line& l : lines) words += l.cues.size();
        printf("%s: %s, %d timed lines, %d timed words\n", qPrintable(t.title), r == Library::Found ? "found" : r == Library::Missing ? "missing" : "offline", int(lines.size()), words);
        fflush(stdout);
        found = found || !lines.isEmpty();
    });
    // With a small cover given, a larger one of the same picture should be found.
    // A plain grey picture must never be replaced.
    QImage small(64, 64, QImage::Format_RGB32);
    small.fill(Qt::gray);
    const bool real = a.size() > 5 && small.load(a[5]);
    bool cover = !real;
    library.cover(t, small, [&](const QImage& i, const QUrl&) { cover = real && i.width() > small.width(); printf("cover: %d wide from %d%s\n", i.width(), small.width(), real ? "" : ", accepted for a grey picture"); });
    QTimer::singleShot(20000, &app, [&] { app.exit(found && cover ? 0 : 1); });
    return app.exec();
}
