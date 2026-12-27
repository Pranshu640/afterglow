#!/bin/bash
# Start the packed app on a bare system with a virtual display and a pretend
# player, and keep a picture of what it shows. Used by the workflow in containers.
set -eu
case "$1" in
  apt) export DEBIAN_FRONTEND=noninteractive; apt-get update -qq; apt-get install -y -qq --no-install-recommends xvfb dbus libgl1 libegl1 libgl1-mesa-dri libfontconfig1 libx11-xcb1 python3-dbus python3-gi imagemagick x11-apps libxcb-dri3-0 >/dev/null ;;
  dnf) dnf install -y -q xorg-x11-server-Xvfb dbus-daemon mesa-libGL mesa-libEGL mesa-dri-drivers fontconfig libX11-xcb python3-dbus python3-gobject-base ImageMagick >/dev/null ;;
  pacman) pacman -Syu --noconfirm --quiet xorg-server-xvfb dbus mesa fontconfig libx11 python-dbus python-gobject imagemagick ttf-dejavu >/dev/null ;;
  zypper) zypper -q -n install xorg-x11-server-Xvfb dbus-1-daemon Mesa-libGL1 Mesa-libEGL1 Mesa-dri fontconfig libX11-xcb1 python3-dbus-python python3-gobject ImageMagick >/dev/null ;;
esac
. /etc/os-release; echo "$PRETTY_NAME, $(ldd --version 2>&1 | head -1)"
mkdir -p shot /tmp/rt; chmod 777 shot; chmod 700 /tmp/rt
export XDG_RUNTIME_DIR=/tmp/rt DISPLAY=:9 HOME=/tmp/home APPIMAGE_EXTRACT_AND_RUN=1
mkdir -p $HOME
Xvfb :9 -screen 0 1280x800x24 >/dev/null 2>&1 &
sleep 2
dbus-run-session -- bash -c '
  python3 linux/tests/player.py & P=$!
  sleep 1
  ${AFTERGLOW:-app/Afterglow-x86_64.AppImage} --lyrics >shot/log.txt 2>&1 & A=$!
  sleep 12
  import -window root shot/window.png || true
  python3 linux/tests/player.py --heard || { echo "The player heard nothing"; cat shot/log.txt; exit 1; }
  kill -0 $A || { echo "It stopped"; cat shot/log.txt; exit 1; }
  kill $A $P'
cat shot/log.txt
! grep -iE "failed to load|cannot open|unavailable|error while" shot/log.txt
COLORS=$(identify -format %k shot/window.png); echo "$COLORS colors on screen"; [ "$COLORS" -gt 500 ]
