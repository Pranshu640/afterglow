// The same cases as Tests/Checks.swift, so both apps follow the same rules.
#include "core/follow.h"
#include "core/text.h"
#include "core/timing.h"
#include "ui/spring.h"
#include <QCoreApplication>
#include <QSettings>
#include <QTemporaryDir>
#include <cstdio>

static int count = 0, failed = 0;
static void check(bool ok, const char* name) {
    ++count;
    if (!ok) { ++failed; fprintf(stderr, "FAILED: %s\n", name); }
}
static bool near(double a, double b, double by = 1e-6) { return std::abs(a - b) < by; }
static QVector<double> times(const Lines& l) { QVector<double> v; for (auto& x : l) v.append(x.time); return v; }
static QStringList texts(const Lines& l) { QStringList v; for (auto& x : l) v.append(x.text); return v; }
static QVector<double> starts(const Score& s) { QVector<double> v; for (auto& x : s.words) v.append(x.start); return v; }
static QStringList texts(const Score& s) { QStringList v; for (auto& x : s.words) v.append(x.text); return v; }

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    const double base = 1700000000;
    struct Source { QString player, title, artist; };
    for (const Source& s : QVector<Source>{
             {"rhythmbox", "Pacific Crossing", "Afterglow"}, {"spotify", "Pacific Crossing", "Afterglow"},
             {"chromium", "Afterglow - Pacific Crossing (Official Music Video)", "AfterglowVEVO"},
             {"firefox", "Pacific Crossing - YouTube Music", "Afterglow - Topic"},
             {"brave", "Pacific Crossing [Official Audio]", "Afterglow"}, {"vlc", "Pacific Crossing", "Afterglow"}}) {
        Track t;
        t.player = s.player; t.title = s.title; t.artist = s.artist;
        t.elapsed = 20.25; t.duration = 234; t.stamp = base; t.playing = true; t.rate = 1.5; t.canSeek = true;
        check(t.lookup().title == "Pacific Crossing" && t.lookup().artist == "Afterglow", "Cleanup");
        check(t.position(base + 2) == 23.25, "Clock");
        check(t.position(base + 200) == 234, "End");
        check(t.seekable(), "Capabilities");
        Song a, b;
        a.trackName = b.trackName = "Pacific Crossing";
        a.artistName = "Afterglow"; a.duration = 234; a.synced = "[00:05.14]Example";
        b.artistName = "Other"; b.duration = 319; b.synced = "[00:01]Other";
        const Song* best = Song::best({b, a}, t);
        check(best && best->artistName == "Afterglow", "Song matching");
        t.playing = false;
        check(t.position() == 20.25, "Pause");
    }
    const Lines lines = Line::parse("[ar:Artist]\r\n[offset:250]\r\n[01:00.00][00:02.50]Line one\n[00:07:5]<00:07.50>Line two\n[01:02.333]");
    check(times(lines) == QVector<double>{2.25, 7.25, 59.75}, "LRC timestamps");
    check(texts(lines) == QStringList{"Line one", "Line two", "Line one"}, "Synced lyrics");
    check(!Track().present(), "Idle");
    { Track live; live.player = "firefox"; live.canSeek = true; check(!live.seekable(), "Live stream"); }
    check(clockText(3904.8) == "1:05:04", "Video duration");
    const Lines enhanced = Line::parse("[offset:500]\n[00:10.00]<00:10.00>Blue <00:11.00>stars<00:13.00>");
    check(enhanced.size() == 1 && enhanced[0].text == "Blue stars", "Enhanced LRC text");
    const Line cue = enhanced[0];
    check(cue.cues[0].time == 9.5 && cue.cues[1].time == 10.5 && cue.cues[2].time == 12.5, "Word offsets");
    check(cue.progress(10.5, 14) == 0.5, "Halfway cue");
    check(cue.progress(12.55, 14) == 1, "Ending cue");
    const Line regular{2, "Example", {}};
    check(regular.progress(1, 5) == 0 && regular.progress(5, 5) == 1, "Line boundaries");
    check(regular.progress(3, 5) < regular.progress(4, 5), "Forward sweep");
    const Score scored(enhanced, 52);
    check(starts(scored) == QVector<double>{9.5, 10.5}, "Follow word anchors");
    check(scored.words.last().end == 12.5, "Hold last word");
    check(scored.cursor(9.49) == -1 && scored.cursor(9.5) == 0, "Lead in");
    check(scored.cursor(10.5) == 1 && scored.cursor(10.49) == 0, "Seek both ways");
    check(scored.visible(0, 1, 3).from == 0 && scored.visible(0, 1, 3).to == 2, "Clamp depth window");
    const Score demo(Line::parse("[00:01.00]An open road\n[00:02.00]On we go\n[00:10.00]Past the bend"), 13);
    check(demo.words.size() == 9 && demo.ranges[2].from == 6 && demo.ranges[2].to == 9, "Group by line");
    check(demo.words[2].end == 2 && demo.words[5].end < 9, "Instrumental gap");
    check(demo.cursor(10) == 6, "Resume at new line");
    check(Score({}, 0).cursor(1) == -1, "No synced lyrics");
    { Track p; p.player = "vlc"; p.elapsed = 1; p.rate = 1; p.stamp = wallClock(); check(p.position(wallClock() + 100) == 1, "Paused clock"); }
    const Score spaced(Line::parse("[00:01.00]Sky<00:01.25>   high<00:02.00>"), 10);
    check(starts(spaced) == QVector<double>{1, 1.25}, "Timestamp before whitespace");
    const Score multilingual(Line::parse(QString::fromUtf8("[00:01.00]शाम की रोशनी\n[00:04.00]Café au lait")), 7);
    check(texts(multilingual) == QStringList{QString::fromUtf8("शाम"), QString::fromUtf8("की"), QString::fromUtf8("रोशनी"), QString::fromUtf8("Café"), "au", "lait"}, "Unicode tokenization");
    check(Text::key(QString::fromUtf8("Café,")) == "cafe" && Text::key(QString::fromUtf8("की")) == QString::fromUtf8("की"), "Accents go, vowel signs stay");

    // Timing corrections
    QTemporaryDir folder;
    const QString file = folder.filePath("timing.ini");
    Track a, b, video;
    a.player = b.player = "spotify"; video.player = "firefox";
    a.artist = b.artist = video.artist = "Example";
    a.title = video.title = "Blue"; b.title = "Green";
    {
        QSettings store(file, QSettings::IniFormat);
        LyricTiming timing(&store);
        timing.select(a);
        check(timing.seconds() == 0, "Start on original timestamps");
        check(demo.frame(0.999 + timing.seconds()).index == -1, "No early lyric");
        check(demo.frame(1.0 + timing.seconds()).index == 0, "Exact cue");
        timing.adjust(-1);
        check(timing.seconds() == -0.1 && timing.label().contains("later"), "Delay by one tenth");
        check(demo.frame(1.099 + timing.seconds()).index == -1 && demo.frame(1.1 + timing.seconds()).index == 0, "Later shifts playback boundary");
        timing.select(b);
        check(timing.steps == 0, "Separate songs");
        timing.adjust(1);
        check(timing.seconds() == 0.1 && timing.label().contains("earlier"), "Earlier by one tenth");
        timing.select(video);
        check(timing.seconds() == 0, "Separate video intros");
    }
    {
        QSettings store(file, QSettings::IniFormat);
        LyricTiming timing(&store);
        timing.select(a);
        check(timing.seconds() == -0.1, "Restore later timing");
        timing.reset();
        timing.select(b);
        check(timing.seconds() == 0.1, "Reset only the selected song");
        timing.select(a);
        check(timing.seconds() == 0, "Reset persists");
        for (int i = 0; i < 10; ++i) timing.adjust(-1);
        for (int i = 0; i < 10; ++i) timing.adjust(1);
        check(timing.seconds() == 0, "No accumulated rounding error");
        timing.adjust(101);
        check(timing.seconds() == 10, "Limit earlier");
        timing.adjust(-201);
        check(timing.seconds() == -10, "Limit later");
        timing.select(Track());
        check(timing.seconds() == 0, "Clear after playback stops");
    }
    const Line brief{1, "Hold on", {}};
    check(brief.progress(3, 5) == 0.5, "Sweep spans the whole interval");
    const Score sustained({brief, Line{5, "Here", {}}}, 8);
    check(sustained.words[1].start > 3 && sustained.words[1].end == 5, "Short phrases can extend to next line");
    for (double rate : {0.5, 1.0, 1.5, 2.0}) {
        Track p = a;
        p.stamp = base; p.rate = rate; p.playing = true;
        Lines many;
        for (int i = 1; i <= 120; ++i) many.append({double(i * 3), "Line", {}});
        const Score anchors(many, 365);
        for (int second : {3, 180, 360}) {
            const double stamp = p.position(base + second / rate);
            check(anchors.frame(stamp).index == second / 3 - 1, "Clock follows rate across track");
            check(anchors.frame(stamp - 0.1).index == second / 3 - 2, "No premature transition");
        }
    }
    const CueFrame rest = demo.frame(7);
    check(rest.interlude && rest.index == 5 && rest.wake == 10, "Retain lyrics for break");
    check(!demo.frame(10).interlude && demo.frame(10).index == 6, "Leave break exactly");
    check(demo.frame(0).index == -1 && demo.frame(0).wake == 1, "No word before first cue");
    check(demo.frame(20).index == 8 && std::isinf(demo.frame(20).wake), "Retain outro");
    const Score instrumental(Line::parse(QString::fromUtf8("[00:01.00]Last line\n[00:04.00]♪\n[00:06.00][Instrumental]\n[00:10.00]Next line")), 13);
    check(instrumental.words.size() == 4 && instrumental.frame(8).index == 1, "Do not replace text with a marker");
    const CueFrame empty = Score({}, 100).frame(50);
    check(empty.interlude && empty.index == -1 && std::isinf(empty.wake), "No words or timer for instrumental track");
    TempoMeter meter, silence;
    std::optional<double> measured;
    for (int t = 0; t < 800; ++t) if (auto v = meter.add(t % 50 == 0 ? 1 : 0)) measured = v;
    check(measured && *measured == 120, "Tempo from level changes");
    bool ghost = false;
    for (int t = 0; t < 800; ++t) if (silence.add(0)) ghost = true;
    check(!ghost, "No tempo from silence");
    const Score quick(Line::parse("[00:01.00]One <00:01.10>two <00:01.20>three"), 3);
    check(quick.frame(1.05).index == 0 && quick.frame(1.15).index == 1, "Rapid words stay separate");

    // Word times
    const Lines song = Line::parse("[00:10.00]Under the yellow light we stay\n[00:14.00]Nobody told me anything\n[00:30.00]Under the yellow light we stay\n[00:34.00]Going home");
    const auto plan = WordTimes::words(song, 60);
    check(plan.size() == 18 && plan[6].line == 1 && plan[6].ordinal == 0, "One entry per word");
    const Score even(WordTimes::retimed(song, 60), 60);
    check(texts(even) == texts(Score(song, 60)), "Retiming keeps the text");
    bool ordered = true;
    for (int i = 1; i < even.words.size(); ++i) ordered = ordered && even.words[i - 1].start <= even.words[i].start;
    check(ordered, "Words stay in order");
    check(even.words[0].start == 10 && even.words[6].start == 14, "Lines keep their published start");
    // The singer is half a second late and slower than the estimate.
    QVector<Heard> sung;
    for (int i = 0; i < 10; ++i) sung.append({plan[i].key, plan[i].time + 0.5, plan[i].time + 0.7, 0.9});
    const auto found = Align::match(sung, plan, std::nullopt);
    check(found && near(found->offset, 0.5, 0.01) && found->words.size() == 10, "Find the offset");
    if (found) {
        const Score moved(WordTimes::retimed(song, 60, found->words, 0.5), 60);
        check(near(moved.words[3].start, sung[3].start, 0.001), "Heard words land where they were sung");
        check(near(moved.words[10].start, 30.5, 0.02), "Later lines move with the singer");
    }
    QVector<Heard> wrong;
    for (const QString& w : {"completely", "different", "words", "from", "another", "record", "entirely"}) wrong.append({w, 10.0 + wrong.size(), 10.5 + wrong.size(), 0.9});
    check(!Align::match(wrong, plan, std::nullopt), "Ignore words from another song");
    check(Align::likeness("runnin", "running") > 0.6 && Align::likeness("love", "door") == 0, "Similar words");
    const auto hand = HandTimed::parse("<tt xmlns:ttm='x'><body><div><p begin='00:01.000' end='00:03.000'><span begin='00:01.000' end='00:01.400'>Hel</span><span begin='00:01.400' end='00:02.000'>lo</span> <span begin='00:02.100' end='00:03.000'>there</span><span ttm:role='x-translation'>Hola</span></p></div></body></tt>");
    check(texts(hand) == QStringList{"Hello there"} && starts(Score(hand, 9)) == QVector<double>{1.0, 2.1}, "Hand-timed words");
    const QStringList p1{"Till", "Over", "Beyond"}, p2{"river", "mountain", "garden", "station"}, p3{"wander", "linger", "follow", "remember", "borrow"};
    Lines verses, same, longer;
    for (int i = 0; i < 12; ++i) {
        verses.append({i * 4.0 + 3, QString("%1 the %2 we %3 slowly").arg(p1[i % 3], p2[i % 4], p3[i % 5]), {}});
        same.append({verses[i].time + 0.2, QString(verses[i].text).replace("Till", "'Til"), {}});
        longer.append({same[i].time + (i > 5 ? 9 : 0), same[i].text, {}});
    }
    check(HandTimed::fits(verses, same, 60), "Same recording, other spelling");
    check(!HandTimed::fits(verses, longer, 60), "Reject a longer edit");
    // A correction never skips a word or goes back while one is on screen.
    auto phrase = [](QVector<double> t) {
        return Lines{Line{t[0], "one two three four", {{t[0], 0}, {t[1], 4.0 / 18}, {t[2], 8.0 / 18}, {t[3], 14.0 / 18}}}, Line{12, "five six", {}}};
    };
    const Lines slow = phrase({1, 2, 3, 4}), fast = phrase({1, 1.4, 1.8, 2.2});
    check(Score::swap(slow, fast, 20, 1.2) == std::optional(fast), "Take a correction that keeps the word");
    const auto held = Score::swap(slow, fast, 20, 2.5);
    check(held && (*held)[0] == slow[0], "Finish the line instead of skipping");
    const auto back = Score::swap(fast, slow, 20, 2.5);
    check(back && (*back)[0] == fast[0], "Never go back");
    // One "baby" heard halfway between two of them says nothing about which it was.
    const auto echo = WordTimes::words({Line{10, "Baby baby come with me tonight", {}}, Line{14, "Under the silver moon", {}}}, 30);
    QVector<Heard> around{{"baby", (echo[0].time + echo[1].time) / 2, echo[1].time + 0.1, 1}};
    for (int i = 2; i < echo.size(); ++i) around.append({echo[i].key, echo[i].time, echo[i].time + 0.2, 1});
    const auto unclear = Align::match(around, echo, 0.0);
    check(unclear && !unclear->words.contains(0) && !unclear->words.contains(1) && unclear->words.contains(2), "Unclear repeats are left alone");
    // Rows cover every word once, in order, whatever the length.
    const Score many({Line{1, "Oh", {}}, Line{3, "I said I would never think I was better alone but the weather might not be forever", {}}, Line{9, "Supercalifragilisticexpialidocious yes", {}}}, 15);
    for (int tallest = 1; tallest <= 4; ++tallest) {
        const Rows rows(many, false, 5, tallest, [](const QString& s) { return s.size() * 0.58; });
        int next = 0, row = 0;
        bool words = rows.rowOf.size() == many.words.size() && rows.pageOf.size() == many.words.size(), pages = true;
        for (const Row& r : rows.rows) for (int k = r.words.from; k < r.words.to; ++k) words = words && k == next++;
        for (const Range& p : rows.pages) { pages = pages && p.size() >= 1 && p.size() <= tallest; for (int r = p.from; r < p.to; ++r) pages = pages && r == row++; }
        check(words && next == many.words.size(), "Rows cover the lyrics");
        check(pages && row == rows.rows.size(), "Pages cover the rows");
    }
    // Springs: no jump in place or speed when a move is interrupted, and no bounce.
    Spring s(0);
    s.go(100, 20, 0);
    const auto before = s.at(0.08);
    s.go(-40, 25, 0.08);
    const auto after = s.at(0.08);
    check(near(before.value, after.value) && near(before.speed, after.speed), "Interrupted moves keep place and speed");
    Spring q(0);
    q.go(10, 20, 0);
    bool over = false;
    for (double t = 0; t < 2; t += 0.005) over = over || q.at(t).value > 10.0001;
    check(!over && near(q.at(q.ends(0.01)).value, 10, 0.02), "Settle without a bounce");
    if (failed) { fprintf(stderr, "%d of %d checks failed\n", failed, count); return 1; }
    printf("Passed %d model checks\n", count);
}
