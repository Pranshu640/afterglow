#include "record.h"
#include "../src/app.h"
#include "../src/player.h"
#include <QAnimationDriver>
#include <QCommandLineParser>
#include <QCoreApplication>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QThreadPool>
#include <cstdio>

// Moves the interface's own animations with the same clock.
class Stepper : public QAnimationDriver {
public:
    double at = 0;
    void step(double seconds) { at += seconds * 1000; advanceAnimation(); }
    qint64 elapsed() const override { return qint64(at); }
};

void Record::options(QCommandLineParser& args) { args.addOption({"record", "Record a scripted session.", "spec"}); }
bool Record::run(const QCommandLineParser& args, App& app, Player& player) {
    if (!args.isSet("record")) return false;
    QFile f(args.value("record"));
    if (!f.open(QIODevice::ReadOnly)) return false;
    const auto spec = QJsonDocument::fromJson(f.readAll()).object();
    wallFixed = 1.8e9;
    FrameClock::fixed = 1000;
    auto* driver = new Stepper;
    driver->install();
    app.show("main");
    auto* engine = app.findChild<QQmlApplicationEngine*>();
    auto* window = qobject_cast<QQuickWindow*>(engine->rootObjects().first());
    const auto size = spec["size"].toArray();
    window->resize(size[0].toInt(1280), size[1].toInt(832));
    Track t;
    t.player = "recorder"; t.title = spec["title"].toString(); t.artist = spec["artist"].toString();
    t.duration = spec["duration"].toDouble(200);
    t.canPlay = t.canPause = t.canSeek = t.canNext = t.canPrevious = t.playing = true;
    t.rate = 1;
    if (spec.contains("bpm")) t.bpm = spec["bpm"].toDouble();
    player.track = t;
    player.rhythm->match(t);
    player.mood->setArt(QImage(spec["cover"].toString()));
    QTimer::singleShot(700, &app, [spec, window, driver, &app, &player] {
        const double fps = spec["fps"].toDouble(60);
        QProcess film;
        const QString out = spec["out"].toString();
        auto* stage = window->contentItem()->findChildren<QQuickItem*>().value(0);
        QFile lrc(spec["lrc"].toString());
        if (lrc.open(QIODevice::ReadOnly)) {
            player.openFile(QUrl::fromLocalFile(lrc.fileName()));
            player.track.elapsed = 0;
        }
        emit player.trackChanged();
        for (const auto& v : spec["scenes"].toArray()) {
            const auto s = v.toObject();
            if (s.contains("style")) player.setStyle(s["style"].toString());
            player.setPage(s["page"].toString("lyrics"));
            if (s.contains("finish")) player.mood->set_finish(s["finish"].toString());
            if (s.contains("poster")) player.mood->set_poster(s["poster"].toBool());
            if (s.contains("shade")) player.mood->set_shade(s["shade"].toDouble());
            QThreadPool::globalInstance()->waitForDone();
            // A run-up lets everything settle before the first kept frame.
            const double lead = s["runup"].toDouble(1.5), length = s["seconds"].toDouble(3);
            player.track.elapsed = std::max(0.0, s["from"].toDouble() - lead);
            player.track.stamp = wallFixed;
            emit player.moved();
            const int skip = int(lead * fps), count = int(length * fps);
            for (int i = 0; i < skip + count; ++i) {
                wallFixed += 1 / fps;
                FrameClock::fixed += 1 / fps;
                driver->step(1 / fps);
                if (stage) stage->setProperty("watching", s["immersed"].toBool(true));
                QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);
                if (i < skip && i % 3) continue;
                const QImage image = window->grabWindow().convertToFormat(QImage::Format_RGB32);
                if (i < skip) continue;
                if (!out.isEmpty()) {
                    if (film.state() == QProcess::NotRunning) {
                        film.setProcessChannelMode(QProcess::ForwardedErrorChannel);
                        film.start("ffmpeg", {"-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "bgra", "-s", QString("%1x%2").arg(image.width()).arg(image.height()), "-r", QString::number(fps), "-i", "-", "-c:v", "libx264", "-crf", "17", "-preset", "veryfast", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out});
                        film.waitForStarted();
                    }
                    film.write(reinterpret_cast<const char*>(image.constBits()), image.sizeInBytes());
                    film.waitForBytesWritten(-1);
                }
                if (i == skip + count - 1 && s.contains("still")) image.save(s["still"].toString());
            }
            fprintf(stderr, "%s\n", qPrintable(s["style"].toString(s["page"].toString())));
        }
        film.closeWriteChannel();
        film.waitForFinished(-1);
        app.Quit();
    });
    return true;
}
