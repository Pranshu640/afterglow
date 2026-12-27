#include "sound.h"
#include <QFile>
#include <QVariantMap>
#include <pulse/pulseaudio.h>

static const double hertz = 16000, keep = 26;

Sound::Sound(QObject* parent) : QObject(parent) {}
Sound::~Sound() {
    stopListening();
    if (!loop) return;
    pa_threaded_mainloop_stop(loop);
    if (context) { pa_context_disconnect(context); pa_context_unref(context); }
    pa_threaded_mainloop_free(loop);
}
void Sound::start() {
    if (loop) return;
    loop = pa_threaded_mainloop_new();
    context = pa_context_new(pa_threaded_mainloop_get_api(loop), "Afterglow");
    pa_context_set_state_callback(context, [](pa_context*, void* self) { static_cast<Sound*>(self)->state(); }, this);
    pa_context_connect(context, nullptr, PA_CONTEXT_NOFAIL, nullptr);
    pa_threaded_mainloop_start(loop);
}
void Sound::state() {
    if (pa_context_get_state(context) != PA_CONTEXT_READY) return;
    pa_context_set_subscribe_callback(context, [](pa_context*, pa_subscription_event_type_t, uint32_t, void* self) { static_cast<Sound*>(self)->refresh(); }, this);
    if (auto* o = pa_context_subscribe(context, pa_subscription_mask_t(PA_SUBSCRIPTION_MASK_SINK | PA_SUBSCRIPTION_MASK_SERVER), nullptr, nullptr)) pa_operation_unref(o);
    refresh();
}
void Sound::refresh() {
    auto server = [](pa_context* c, const pa_server_info* info, void* self) {
        if (!info || !info->default_sink_name) return;
        struct Box { Sound* sound; QString main; QVariantList list; };
        auto* box = new Box{static_cast<Sound*>(self), QString::fromUtf8(info->default_sink_name), {}};
        auto each = [](pa_context*, const pa_sink_info* s, int end, void* data) {
            auto* box = static_cast<Box*>(data);
            Sound* self = box->sound;
            if (end) {
                QMetaObject::invokeMethod(self, [self, list = box->list, main = box->main] {
                    self->m_devices = list;
                    self->m_available = false;
                    for (const auto& d : list) {
                        const auto m = d.toMap();
                        if (m["id"] != main) continue;
                        self->m_sink = main;
                        self->m_name = m["name"].toString();
                        self->m_volume = m["volume"].toDouble();
                        self->m_muted = m["muted"].toBool();
                        self->channels = m["channels"].toInt();
                        self->m_latency = m["latency"].toDouble();
                        self->m_available = true;
                    }
                    emit self->changed();
                });
                delete box;
                return;
            }
            box->list.append(QVariantMap{{"id", QString::fromUtf8(s->name)}, {"name", QString::fromUtf8(s->description)}, {"volume", double(pa_cvolume_avg(&s->volume)) / PA_VOLUME_NORM}, {"muted", s->mute != 0}, {"channels", s->volume.channels}, {"latency", s->latency / 1e6}, {"current", QString::fromUtf8(s->name) == box->main}});
        };
        if (auto* o = pa_context_get_sink_info_list(c, each, box)) pa_operation_unref(o); else delete box;
    };
    if (auto* o = pa_context_get_server_info(context, server, this)) pa_operation_unref(o);
}
void Sound::change(double v) {
    if (!m_available) return;
    m_volume = std::clamp(v, 0.0, 1.0);
    pa_threaded_mainloop_lock(loop);
    pa_cvolume all;
    pa_cvolume_set(&all, channels, pa_volume_t(m_volume * PA_VOLUME_NORM));
    if (auto* o = pa_context_set_sink_volume_by_name(context, m_sink.toUtf8(), &all, nullptr, nullptr)) pa_operation_unref(o);
    pa_threaded_mainloop_unlock(loop);
    if (m_muted && v > 0) mute(false);
    emit changed();
}
void Sound::mute(bool on) {
    if (!m_available) return;
    m_muted = on;
    pa_threaded_mainloop_lock(loop);
    if (auto* o = pa_context_set_sink_mute_by_name(context, m_sink.toUtf8(), on, nullptr, nullptr)) pa_operation_unref(o);
    pa_threaded_mainloop_unlock(loop);
    emit changed();
}
void Sound::select(const QString& device) {
    if (!context) return;
    pa_threaded_mainloop_lock(loop);
    if (auto* o = pa_context_set_default_sink(context, device.toUtf8(), nullptr, nullptr)) pa_operation_unref(o);
    pa_threaded_mainloop_unlock(loop);
}

// MARK: One player's sound

static bool childOf(uint pid, uint parent) {
    for (int i = 0; i < 8 && pid > 1; ++i) {
        if (pid == parent) return true;
        QFile f(QString("/proc/%1/stat").arg(pid));
        if (!f.open(QIODevice::ReadOnly)) return false;
        const QByteArray row = f.readAll();
        pid = row.mid(row.lastIndexOf(')') + 2).split(' ').value(1).toUInt();
    }
    return false;
}
struct Find { uint pid; QStringList names; pa_threaded_mainloop* loop; uint32_t input = PA_INVALID_INDEX, sink = PA_INVALID_INDEX; int score = 0; QByteArray monitor; };
bool Sound::listen(uint pid, const QStringList& names) {
    if (stream) return true;
    if (!context || pa_context_get_state(context) != PA_CONTEXT_READY) return false;
    Find find;
    find.pid = pid; find.names = names; find.loop = loop;
    pa_threaded_mainloop_lock(loop);
    auto wait = [this](pa_operation* o) { if (!o) return; while (pa_operation_get_state(o) == PA_OPERATION_RUNNING) pa_threaded_mainloop_wait(loop); pa_operation_unref(o); };
    wait(pa_context_get_sink_input_info_list(context, [](pa_context*, const pa_sink_input_info* i, int end, void* data) {
        auto* f = static_cast<Find*>(data);
        if (end) { pa_threaded_mainloop_signal(f->loop, 0); return; }
        const char* id = pa_proplist_gets(i->proplist, PA_PROP_APPLICATION_PROCESS_ID);
        int score = id && f->pid && childOf(QByteArray(id).toUInt(), f->pid) ? 4 : 0;
        // A sandboxed player has another process number, so go by its name.
        for (const char* key : {PA_PROP_APPLICATION_NAME, PA_PROP_APPLICATION_PROCESS_BINARY, PA_PROP_APPLICATION_ID}) {
            const char* v = pa_proplist_gets(i->proplist, key);
            for (const QString& n : f->names) if (v && !n.isEmpty() && QString::fromUtf8(v).contains(n, Qt::CaseInsensitive)) score = std::max(score, 2);
        }
        if (score && !i->corked) ++score;
        if (score > f->score) { f->score = score; f->input = i->index; f->sink = i->sink; }
    }, &find));
    if (find.input != PA_INVALID_INDEX)
        wait(pa_context_get_sink_info_by_index(context, find.sink, [](pa_context*, const pa_sink_info* s, int end, void* data) {
            auto* f = static_cast<Find*>(data);
            if (end) pa_threaded_mainloop_signal(f->loop, 0); else f->monitor = s->monitor_source_name;
        }, &find));
    if (!find.monitor.isEmpty()) {
        const pa_sample_spec spec{PA_SAMPLE_FLOAT32LE, uint32_t(hertz), 1};
        pa_buffer_attr size{uint32_t(-1), uint32_t(-1), uint32_t(-1), uint32_t(-1), uint32_t(hertz * 4 / 25)};
        { std::lock_guard g(lock); ring.clear(); quiet = 0; meter = {}; sum = peak = 0; samples = blocks = 0; }
        stream = pa_stream_new(context, "Live rhythm", &spec, nullptr);
        pa_stream_set_monitor_stream(stream, find.input);
        pa_stream_set_read_callback(stream, [](pa_stream*, size_t, void* self) { static_cast<Sound*>(self)->heard(); }, this);
        if (pa_stream_connect_record(stream, find.monitor, &size, pa_stream_flags_t(PA_STREAM_ADJUST_LATENCY | PA_STREAM_DONT_MOVE | PA_STREAM_AUTO_TIMING_UPDATE | PA_STREAM_INTERPOLATE_TIMING)) < 0) { pa_stream_unref(stream); stream = nullptr; }
    }
    pa_threaded_mainloop_unlock(loop);
    return stream != nullptr;
}
void Sound::stopListening() {
    if (!stream) return;
    pa_threaded_mainloop_lock(loop);
    pa_stream_set_read_callback(stream, nullptr, nullptr);
    pa_stream_disconnect(stream);
    pa_stream_unref(stream);
    stream = nullptr;
    pa_threaded_mainloop_unlock(loop);
    std::lock_guard g(lock);
    ring.clear();
}
void Sound::heard() {
    const void* data = nullptr;
    size_t bytes = 0;
    while (pa_stream_readable_size(stream) > 0) {
        if (pa_stream_peek(stream, &data, &bytes) < 0 || !bytes) break;
        const auto* values = static_cast<const float*>(data);
        const int n = int(bytes / 4);
        // When these samples reached the monitor, on the wall clock.
        pa_usec_t behind = 0;
        int negative = 0;
        pa_stream_get_latency(stream, &behind, &negative);
        const double start = wallClock() - (negative ? 0 : behind / 1e6) - n / hertz;
        std::lock_guard g(lock);
        if (!ring.empty() && std::abs(start - (clock + ring.size() / hertz)) > 0.12) ring.clear();
        if (ring.empty()) clock = start;
        bool loud = false;
        for (int i = 0; i < n; ++i) {
            const float v = data ? values[i] : 0;
            if (std::abs(v) > 1e-5f) loud = true;
            ring.push_back(v);
            sum += double(v) * v;
            if (++samples == int(hertz / 100)) {
                const double value = std::sqrt(sum / samples);
                sum = 0; samples = 0; peak = std::max(peak, value);
                const auto bpm = meter.add(value);
                if (++blocks % 10 == 0) { const double strength = std::min(1.0, std::sqrt(peak * 3.5)); peak = 0; emit level(strength); }
                if (bpm) emit tempo(*bpm);
            }
        }
        quiet = loud ? 0 : quiet + n / hertz;
        const size_t limit = size_t(keep * hertz);
        if (ring.size() > limit + size_t(hertz * 4)) { const size_t extra = ring.size() - limit; ring.erase(ring.begin(), ring.begin() + long(extra)); clock += extra / hertz; }
        pa_stream_drop(stream);
    }
}
Sound::Clip Sound::recent(double since) {
    std::lock_guard g(lock);
    const size_t skip = std::min(ring.size(), size_t(std::max(0.0, (since - clock) * hertz)));
    return {std::vector<float>(ring.begin() + long(skip), ring.end()), clock + skip / hertz, hertz, quiet};
}
