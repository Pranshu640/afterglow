#pragma once
#include "core/follow.h"
#include <QImage>
#include <QNetworkAccessManager>
#include <QObject>
#include <functional>

// Looks things up online: lyrics on LRCLIB, hand-timed words in the AMLL
// database and larger covers in Apple's catalog. Nothing is asked for unless
// the person turned it on.
class Library : public QObject {
    Q_OBJECT
public:
    explicit Library(QObject* parent = nullptr);
    enum Result { Found, Missing, Offline };
    // The callback can run twice: first with the lyrics, then with hand-timed words.
    void lyrics(const Track& track, std::function<void(Result, const Song&)> done);
    void cover(const Track& track, const QImage& original, std::function<void(const QImage&, const QUrl&)> done);
    void artwork(const QString& address, std::function<void(const QImage&)> done);
    void cancel() { ++round; }
    static QByteArray encode(const Song& song);
    static Song decode(const QByteArray& json);
    static QVector<Song> results(const QByteArray& json);
    static double distance(const QVector<uchar>& a, const QVector<uchar>& b);
private:
    using Body = std::function<void(int status, const QByteArray&)>;
    void get(const QUrl& url, int seconds, qint64 most, Body done);
    void ask(int step, const Track& track, quint64 mine, std::function<void(Result, const Song&)> done);
    void handTimed(const Track& track, const Song& song, quint64 mine, std::function<void(Result, const Song&)> done);
    void index(std::function<void()> done);
    void tryFiles(QStringList files, const Track& track, const Song& song, quint64 mine, std::function<void(Result, const Song&)> done);
    struct Entry { QString title, file; QStringList artists; };
    QVector<Entry> entries;
    QNetworkAccessManager net;
    quint64 round = 0, coverRound = 0;
    QVector<double> searches;
    struct Release { QString track, artist, album; double seconds; QUrl thumb, page; int rank; };
    void release(QVector<Release> list, int at, int tried, const QImage& original, quint64 mine, std::function<void(const QImage&, const QUrl&)> done, std::function<void()> none);
    void sizes(const Release& r, QVector<int> edges, const QImage& original, quint64 mine, std::function<void(const QImage&, const QUrl&)> done, std::function<void()> none);
};
