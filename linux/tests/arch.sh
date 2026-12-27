#!/bin/bash
# Arch package tests, run as root in containers by the workflow.
#   arch.sh build   in archlinux:base-devel: makepkg -si as a normal user, then namcap
#   arch.sh fresh   in archlinux:latest: only the package and what it asks for, then start it
# AFTERGLOW_SOURCE replaces the source line, so a commit can test itself.
set -euo pipefail
case "$1" in
  build)
    pacman -Syu --noconfirm --quiet git namcap >/dev/null
    useradd -m builder; echo 'builder ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/builder
    install -d -o builder /home/builder/pkg
    install -o builder -m644 linux/packaging/arch/PKGBUILD /home/builder/pkg/PKGBUILD
    cd /home/builder/pkg
    if [ -n "${AFTERGLOW_SOURCE:-}" ]; then
      git config --system --add safe.directory '*'
      sed -i "s|^source=.*|source=(\"afterglow::git+$AFTERGLOW_SOURCE\")|" PKGBUILD
    fi
    grep ^source= PKGBUILD
    sudo -u builder makepkg -si --noconfirm --noprogressbar 2>&1 | grep -vE '^\(|^\[[0-9]+/[0-9]+\] (Building|Automatic|Generating|Running)'
    echo "== Installed"; pacman -Q afterglow-player-git; pacman -Ql afterglow-player-git | grep -v '/$'
    echo "== namcap"; namcap PKGBUILD; namcap afterglow-player-git-2*.pkg.tar.zst
    ls -la
    install -Dm644 afterglow-player-git-2*.pkg.tar.zst -t /w/arch/
    (cd /w/arch && sha256sum ./*.pkg.tar.zst) ;;
  fresh)
    pacman -Sy --noconfirm --quiet archlinux-keyring >/dev/null; pacman -Su --noconfirm --quiet >/dev/null
    pacman -U --noconfirm --noprogressbar arch/*.pkg.tar.zst 2>&1 | grep -E '^Packages|installing afterglow|error|warning' || true
    pacman -Q afterglow-player-git; pacman -Qo /usr/lib/qt6/plugins/platforms/*wayland* || true
    echo "== Missing libraries"; ldd /usr/bin/afterglow | grep 'not found' && exit 1 || echo none
    pacman -S --noconfirm --quiet xorg-server-xvfb python-dbus python-gobject imagemagick desktop-file-utils >/dev/null
    desktop-file-validate /usr/share/applications/io.github.pranshu640.afterglow.desktop
    AFTERGLOW=/usr/bin/afterglow bash linux/tests/starts.sh installed ;;
esac
