#!/usr/bin/env python3
"""A pretend music player on MPRIS, for tests. It keeps time and writes down what it is asked to do."""
import os, sys, time
import dbus, dbus.service, dbus.mainloop.glib
from gi.repository import GLib

NAME, PATH = "org.mpris.MediaPlayer2.pretend", "/org/mpris/MediaPlayer2"
ROOT, PLAYER, PROPS = "org.mpris.MediaPlayer2", "org.mpris.MediaPlayer2.Player", "org.freedesktop.DBus.Properties"
LOG = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "pretend-player.log")

if "--heard" in sys.argv:
    text = open(LOG).read()
    print(text, end="")
    sys.exit(0 if "Get" in text else 1)


class Player(dbus.service.Object):
    def __init__(self, bus, rounded):
        super().__init__(dbus.service.BusName(NAME, bus), PATH)
        self.at, self.since, self.playing, self.rounded, self.n = 0.0, time.time(), True, rounded, 1
        self.log = open(LOG, "w", buffering=1)

    def place(self):
        now = self.at + (time.time() - self.since if self.playing else 0)
        return float(int(now)) if self.rounded else now

    def meta(self):
        return dbus.Dictionary({
            "mpris:trackid": dbus.ObjectPath("/track/%d" % self.n), "xesam:title": "Test Song %d" % self.n,
            "xesam:artist": dbus.Array(["The Test Tones"], "s"), "xesam:album": "Checks", "mpris:length": dbus.Int64(200_000_000)}, "sv")

    def everything(self):
        return dbus.Dictionary({
            "PlaybackStatus": "Playing" if self.playing else "Paused", "Metadata": self.meta(), "Rate": 1.0,
            "Position": dbus.Int64(self.place() * 1e6), "CanGoNext": True, "CanGoPrevious": True, "CanPlay": True,
            "CanPause": True, "CanSeek": True, "CanControl": True, "Volume": 1.0}, "sv")

    @dbus.service.method(PROPS, "ss", "v")
    def Get(self, interface, name):
        self.log.write("Get %s\n" % name)
        return self.everything()[name]

    @dbus.service.method(PROPS, "s", "a{sv}")
    def GetAll(self, interface):
        self.log.write("GetAll %s\n" % interface)
        return self.everything() if interface == PLAYER else dbus.Dictionary({"Identity": "Pretend Player", "CanRaise": False, "HasTrackList": False}, "sv")

    @dbus.service.signal(PROPS, "sa{sv}as")
    def PropertiesChanged(self, interface, changed, gone): pass

    @dbus.service.signal(PLAYER, "x")
    def Seeked(self, place): pass

    def move(self, to, playing=None):
        self.at, self.since = max(0.0, to), time.time()
        if playing is not None: self.playing = playing

    @dbus.service.method("test.Truth", out_signature="ddb")
    def Truth(self):
        now = time.time()
        return now, self.at + (now - self.since if self.playing else 0), self.playing

    @dbus.service.method(PLAYER)
    def PlayPause(self):
        self.log.write("PlayPause\n")
        self.move(self.at + (time.time() - self.since if self.playing else 0), not self.playing)
        self.PropertiesChanged(PLAYER, {"PlaybackStatus": "Playing" if self.playing else "Paused"}, [])

    @dbus.service.method(PLAYER)
    def Next(self):
        self.log.write("Next\n")
        self.n += 1
        self.move(0)
        self.PropertiesChanged(PLAYER, {"Metadata": self.meta()}, [])

    @dbus.service.method(PLAYER, "ox")
    def SetPosition(self, track, place):
        self.log.write("SetPosition %s %.3f\n" % (track, place / 1e6))
        self.move(place / 1e6)
        self.Seeked(dbus.Int64(place))


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
player = Player(dbus.SessionBus(), "--whole-seconds" in sys.argv)
GLib.MainLoop().run()
