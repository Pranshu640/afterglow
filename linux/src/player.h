#pragma once
#include "core/follow.h"
#include "core/timing.h"
#include "library.h"
#include "mood.h"
#include "mpris.h"
#include "rhythm.h"
#include "sound.h"
#include <QFileSystemWatcher>
#include <QTimer>
#include <QVariantMap>

class Follower;

class Player : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool present READ present NOTIFY trackChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY trackChanged)
    Q_PROPERTY(QString title READ title NOTIFY trackChanged)
    Q_PROPERTY(QString artist READ artist NOTIFY trackChanged)
    Q_PROPERTY(QString trackId READ trackId NOTIFY trackChanged)
    Q_PROPERTY(double duration READ duration NOTIFY trackChanged)
    Q_PROPERTY(bool seekable READ seekable NOTIFY trackChanged)
    Q_PROPERTY(bool canNext READ canNext NOTIFY trackChanged)
    Q_PROPERTY(bool canPrevious READ canPrevious NOTIFY trackChanged)
    Q_PROPERTY(int shuffle READ shuffle NOTIFY trackChanged)
    Q_PROPERTY(int loop READ loop NOTIFY trackChanged)
    Q_PROPERTY(QString source READ source NOTIFY trackChanged)
    Q_PROPERTY(bool canRaise READ canRaise NOTIFY trackChanged)
    Q_PROPERTY(QVariantList sources READ sources NOTIFY sourcesChanged)
    Q_PROPERTY(bool connected READ connected CONSTANT)
    Q_PROPERTY(QString page READ page WRITE setPage NOTIFY pageChanged)
    Q_PROPERTY(QString style READ style WRITE setStyle NOTIFY styleChanged)
    Q_PROPERTY(QStringList styles READ styles CONSTANT)
    Q_PROPERTY(QString lyrics READ lyrics NOTIFY lyricsChanged)
    Q_PROPERTY(QString problem READ problem NOTIFY lyricsChanged)
    Q_PROPERTY(QString plain READ plain NOTIFY lyricsChanged)
    Q_PROPERTY(bool timed READ timed NOTIFY lyricsChanged)
    Q_PROPERTY(bool hasLines READ hasLines NOTIFY lyricsChanged)
    Q_PROPERTY(bool granted READ granted NOTIFY lyricsChanged)
    Q_PROPERTY(bool imported READ imported NOTIFY lyricsChanged)
    Q_PROPERTY(QString timingLabel READ timingLabel NOTIFY lyricsChanged)
    Q_PROPERTY(QString toast READ toast NOTIFY toastChanged)
    Q_PROPERTY(QStringList saved READ saved NOTIFY savedChanged)
    Q_PROPERTY(bool isSaved READ isSaved NOTIFY savedChanged)
    Q_PROPERTY(QString resolution READ resolution NOTIFY coverChanged)
    Q_PROPERTY(QUrl albumUrl READ albumUrl NOTIFY coverChanged)
    Q_PROPERTY(bool highResolution READ highResolution WRITE setHighResolution NOTIFY coverChanged)
    Q_PROPERTY(QVariantList upcoming READ upcoming NOTIFY queueChanged)
    Q_PROPERTY(bool fetchingQueue READ fetchingQueue NOTIFY queueChanged)
    Q_PROPERTY(bool canFollow READ canFollow CONSTANT)
    Q_PROPERTY(bool follow READ follow WRITE setFollow NOTIFY followChanged)
    Q_PROPERTY(QString followStatus READ followStatus NOTIFY followChanged)
    Q_PROPERTY(bool matched READ matched NOTIFY followChanged)
public:
    explicit Player(QObject* parent = nullptr);
    static Player* get() { return self; }
    void start();
    QSettings* settings() { return &store; }

    bool present() const { return track.present(); }
    bool playing() const { return track.playing; }
    QString title() const { return track.title.isEmpty() ? source() : track.title; }
    QString artist() const { return track.artist.isEmpty() ? source() : track.artist; }
    QString trackId() const { return track.id(); }
    double duration() const { return track.duration; }
    bool seekable() const { return track.seekable(); }
    bool canNext() const { return track.canNext; }
    bool canPrevious() const { return track.canPrevious; }
    bool canRaise() const { return track.canRaise; }
    int shuffle() const { return track.shuffle ? int(*track.shuffle) : -1; }
    int loop() const { return track.loop.value_or(-1); }
    QString source() const { auto* s = mpris.current(); return s ? s->name : QString(); }
    QVariantList sources() const;
    bool connected() const { return mpris.connected(); }
    QString page() const { return m_page; }
    void setPage(const QString& p);
    QString style() const { return m_style; }
    void setStyle(const QString& s);
    QStringList styles() const { return {"Flow", "Bloom", "Rush", "Fisheye", "Messages", "Constellation", "Poster", "Video"}; }
    QString lyrics() const { return state; }
    QString problem() const { return reason; }
    QString plain() const { return m_plain; }
    bool timed() const { return !lines.isEmpty() || state == "instrumental"; }
    bool hasLines() const { return !lines.isEmpty(); }
    bool granted() const { return online.contains(track.player); }
    bool imported() const { return local.contains(track.id()); }
    QString timingLabel() const { return timing.label(); }
    QString toast() const { return m_toast; }
    QStringList saved() const { return m_saved; }
    bool isSaved() const { return m_saved.contains(track.id()); }
    QString resolution() const;
    QUrl albumUrl() const { return m_album; }
    bool highResolution() const { return hd; }
    void setHighResolution(bool on);
    QVariantList upcoming() const { return m_upcoming; }
    bool fetchingQueue() const { return fetching; }
    bool canFollow() const;
    bool follow() const;
    void setFollow(bool on);
    QString followStatus() const;
    bool matched() const;

    Q_INVOKABLE double position() const { return track.position(); }
    Q_INVOKABLE QString clock(double seconds) const { return clockText(seconds); }
    Q_INVOKABLE void playPause();
    Q_INVOKABLE void next() { mpris.command("Next"); }
    Q_INVOKABLE void previous() { mpris.command("Previous"); }
    Q_INVOKABLE void seek(double seconds);
    Q_INVOKABLE void skip(double by) { if (seekable()) seek(track.position() + by); }
    Q_INVOKABLE void toggleShuffle() { if (track.shuffle) mpris.setShuffle(!*track.shuffle); }
    Q_INVOKABLE void cycleLoop() { if (track.loop) mpris.setLoop(*track.loop == 2 ? 1 : *track.loop == 1 ? 0 : 2); }
    Q_INVOKABLE void openSource();
    Q_INVOKABLE void chooseSource(const QString& service) { mpris.choose(service); }
    Q_INVOKABLE void toggleLyrics();
    Q_INVOKABLE void loadLyrics();
    Q_INVOKABLE void openFile(const QUrl& file);
    Q_INVOKABLE void clearFile();
    Q_INVOKABLE void adjustTiming(int tenths);
    Q_INVOKABLE void star();
    Q_INVOKABLE void unstar(const QString& id);
    Q_INVOKABLE void copy(const QString& text);
    Q_INVOKABLE void loadQueue();
    Q_INVOKABLE void message(const QString& text);
    Q_INVOKABLE void reconnect() { mpris.refresh(); message("Looking for players again"); }
    Q_INVOKABLE void toggleLive();
    Q_INVOKABLE void listenAgain();
    Q_INVOKABLE void seekWord(double time) { seek(time - delay()); }

    // For the lyric views
    Track track;
    Lines lines;
    Score score;
    quint64 scoreVersion = 0;         // the text changed
    quint64 timingVersion = 0;        // any new timing
    double delay() const;
    static constexpr double lead = 0.07;    // words set off this long before they are sung, so they land on the beat
private:
    static inline Player* self = nullptr;
    QSettings store;
    Mpris mpris;
    Library library;
    Sound* m_sound;
public:
    Mood* mood;
    Rhythm* rhythm;
    Sound* sound() const { return m_sound; }
signals:
    void trackChanged();
    void moved();                     // the clock was corrected
    void sourcesChanged();
    void pageChanged();
    void styleChanged();
    void lyricsChanged();
    void toastChanged();
    void savedChanged();
    void coverChanged();
    void queueChanged();
    void followChanged();
private:
    void accept(const Track& fresh);
    void setLines(const Lines& fresh);
    void show(const Lines& fresh);
    void use(const Song& song);
    void retime(const Lines& better, bool first);
    void updateArt(bool reset);
    void showArt(const QImage& image, const QUrl& page);
    QString localFile() const;
    LyricTiming timing;
    Follower* follower = nullptr;
    QString m_page = "artwork", m_style, state = "off", reason, m_plain, m_toast;
    QStringList m_saved, online;
    QHash<QString, Lines> local;
    QTimer toastTimer, gone, retiming;
    Lines better;
    bool betterFirst = false;
    int betterTries = 0;
    double lastSeek = 0;
    bool hd = true, fetching = false;
    QString artAddress;
    quint64 artRound = 0, queueRound = 0;
    QSize sourceSize;
    QUrl m_album;
    QVariantList m_upcoming;
    QFileSystemWatcher watcher;
};
