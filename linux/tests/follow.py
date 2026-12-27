#!/usr/bin/env python3
"""Checks that Afterglow keeps time with a player and that its commands arrive.
Needs a build with AFTERGLOW_QA, a display and a session bus:
  python3 follow.py /path/to/afterglow"""
import json, os, subprocess, sys, time
import dbus

here = os.path.dirname(os.path.abspath(__file__))
fails = 0


def check(ok, what):
    global fails
    print(("ok      " if ok else "FAILED  ") + what)
    fails += not ok


def run(mode):
    player = subprocess.Popen([sys.executable, here + "/player.py", *mode])
    time.sleep(1)
    app = subprocess.Popen([sys.argv[1]])
    bus = dbus.SessionBus()
    try:
        for _ in range(40):
            time.sleep(0.25)
            if bus.name_has_owner("io.github.pranshu640.afterglow"): break
        time.sleep(3.5)
        state = lambda: json.loads(dbus.Interface(bus.get_object("io.github.pranshu640.afterglow", "/"), "io.github.pranshu640.afterglow").State())
        exact = dbus.Interface(bus.get_object("org.mpris.MediaPlayer2.pretend", "/org/mpris/MediaPlayer2"), "test.Truth")
        remote = dbus.Interface(bus.get_object("org.mpris.MediaPlayer2.pretend", "/org/mpris/MediaPlayer2"), "org.mpris.MediaPlayer2.Player")

        def error():
            s = state()
            at, place, playing = exact.Truth()
            return s["position"] + ((at - s["at"]) if s["playing"] else 0) - place
        kind = "whole seconds" if mode else "exact"
        check(state()["title"] == "Test Song 1" and state()["source"] == "Pretend Player", "finds the player (%s)" % kind)
        worst = max(abs(error()) for _ in range(20) if not time.sleep(0.1))
        check(worst < 0.05, "keeps time with the player (%s): within %.0f ms" % (kind, worst * 1000))
        remote.SetPosition("/track/1", dbus.Int64(90_000_000)); time.sleep(0.3 if not mode else 3)
        check(abs(error()) < 0.05, "follows a seek (%s): %.0f ms" % (kind, error() * 1000))
        remote.PlayPause(); time.sleep(0.4)
        check(state()["playing"] is False or state()["playing"] == False, "pauses with it")
        a = state()["position"]; time.sleep(0.5)
        check(abs(state()["position"] - a) < 0.001, "stays put while paused")
        remote.PlayPause(); time.sleep(0.5 if not mode else 3)
        check(abs(error()) < 0.05, "picks up again: %.0f ms" % (error() * 1000))
        remote.Next(); time.sleep(0.8 if not mode else 3)
        check(state()["title"] == "Test Song 2" and abs(error()) < 0.05, "moves to the next song: %.0f ms" % (error() * 1000))
        player.terminate(); time.sleep(2)
        check(state()["title"] == "", "notices when it is gone")
    finally:
        app.terminate(); player.terminate(); app.wait(5)


run([])
run(["--whole-seconds"])
sys.exit(1 if fails else 0)
