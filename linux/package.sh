#!/bin/bash
# Build Afterglow for Linux and pack everything it needs into one folder.
#   linux/package.sh            build/Afterglow-x86_64.tar.gz
#   APPIMAGETOOL=path ...       also build/Afterglow-x86_64.AppImage
#   QT_DIR=/path/to/qt          use this Qt instead of the one on the PATH
# Needs CMake, Ninja, patchelf, libpulse and Qt 6.4 or later with Quick, SVG,
# Wayland and Shader Tools. The result runs on systems with the same glibc or newer.
set -euo pipefail
cd "$(dirname "$0")/.."
ARCH="$(uname -m)"
QMAKE="${QT_DIR:+$QT_DIR/bin/}qmake6"
[ -n "${QT_DIR:-}" ] && [ ! -x "$QMAKE" ] && QMAKE="$QT_DIR/bin/qmake"
PLUGINS="$("$QMAKE" -query QT_INSTALL_PLUGINS)"
MODULES="$("$QMAKE" -query QT_INSTALL_QML)"
QTLIB="$("$QMAKE" -query QT_INSTALL_LIBS)"
OUT="$PWD/build"
DIR="$OUT/Afterglow.AppDir"
cmake -S linux -B "$OUT/linux" -G Ninja -DCMAKE_BUILD_TYPE=Release ${QT_DIR:+-DCMAKE_PREFIX_PATH="$QT_DIR"}
cmake --build "$OUT/linux"
"$OUT/linux/checks"
rm -rf "$DIR"
DESTDIR="$DIR" cmake --install "$OUT/linux" --prefix /usr --strip >/dev/null

for kind in platforms/libqxcb.so platforms/libqwayland*.so 'xcbglintegrations/*.so' 'egldeviceintegrations/none' \
  'wayland-graphics-integration-client/*.so' 'wayland-shell-integration/*.so' 'wayland-decoration-client/*.so' \
  'imageformats/libq{jpeg,webp,gif,svg}.so' 'tls/*.so' 'platformthemes/libqxdgdesktopportal.so' \
  'platforminputcontexts/*.so'; do
  for file in $(eval "ls $PLUGINS/$kind" 2>/dev/null || true); do
    install -D "$file" "$DIR/usr/plugins/$(basename "$(dirname "$file")")/$(basename "$file")"
  done
done
for module in QtQml QtQuick/Window QtQuick/Controls/Basic QtQuick/Controls/impl QtQuick/Templates QtQuick/Layouts QtQuick/Dialogs Qt/labs/folderlistmodel; do
  [ -d "$MODULES/$module" ] || continue
  mkdir -p "$DIR/usr/qml/$(dirname $module)"
  cp -rL "$MODULES/$module" "$DIR/usr/qml/$(dirname $module)/"
done
for top in QtQuick QtQuick/Controls; do find "$MODULES/$top" -maxdepth 1 -type f -exec cp -L {} "$DIR/usr/qml/$top/" \;; done
find "$DIR/usr/qml" -name '*.qmltypes' -delete
printf '[Paths]\nPrefix = ..\nPlugins = plugins\nQmlImports = qml\n' > "$DIR/usr/bin/qt.conf"

# Libraries that belong to the system: the C library, graphics drivers, and what has to match them.
SKIP='^(ld-linux.*|libc|libm|libdl|librt|libpthread|libresolv|libutil|libstdc\+\+|libgcc_s|libGL|libEGL|libGLX|libOpenGL|libGLdispatch|libdrm|libgbm|libX11|libX11-xcb|libxcb|libxcb-dri[23]|libxcb-glx|libwayland-client|libfontconfig|libfreetype|libexpat|libz|libuuid|libasound|libcom_err|libgpg-error)\.so'
mkdir -p "$DIR/usr/lib"
copy() { # everything a file links to that the system may not have
  LD_LIBRARY_PATH="$QTLIB:${LD_LIBRARY_PATH:-}" ldd "$1" | awk '$3 ~ /^\// {print $1, $3}' | while read -r name path; do
    [[ "$name" =~ $SKIP ]] && continue
    [ -e "$DIR/usr/lib/$name" ] || cp -L "$path" "$DIR/usr/lib/$name"
  done
}
find "$DIR/usr/bin/afterglow" "$DIR/usr/plugins" "$DIR/usr/qml" -type f \( -name '*.so' -o -name afterglow \) | while read -r file; do copy "$file"; done
# Qt opens the TLS library by name when it first needs it.
for name in libssl.so.3 libcrypto.so.3; do
  path="$(ldconfig -p | awk -v n="$name" '$1 == n && /x86-64|AArch64/ {print $NF; exit}')"
  [ -z "$path" ] || cp -L "$path" "$DIR/usr/lib/"
done
patchelf --set-rpath '$ORIGIN/../lib' "$DIR/usr/bin/afterglow"
find "$DIR/usr/lib" -name '*.so*' -type f -exec patchelf --set-rpath '$ORIGIN' {} \;
find "$DIR/usr/plugins" "$DIR/usr/qml" -name '*.so' -type f | while read -r file; do
  patchelf --set-rpath "\$ORIGIN/$(realpath --relative-to="$(dirname "$file")" "$DIR/usr/lib")" "$file"
done
find "$DIR/usr" -name '*.so*' -type f -exec strip --strip-unneeded {} \; 2>/dev/null || true

ln -sf usr/share/icons/hicolor/256x256/apps/io.github.pranshu640.afterglow.png "$DIR/io.github.pranshu640.afterglow.png"
ln -sf io.github.pranshu640.afterglow.png "$DIR/.DirIcon"
ln -sf usr/share/applications/io.github.pranshu640.afterglow.desktop "$DIR/io.github.pranshu640.afterglow.desktop"
printf '#!/bin/sh\nexec "$(dirname "$(readlink -f "$0")")/usr/bin/afterglow" "$@"\n' > "$DIR/AppRun"
chmod +x "$DIR/AppRun"
"$DIR/AppRun" --version

tar -C "$OUT" --transform "s/^Afterglow.AppDir/Afterglow/" --owner=0 --group=0 -czf "$OUT/Afterglow-$ARCH.tar.gz" Afterglow.AppDir
if [ -n "${APPIMAGETOOL:-}" ]; then
  ARCH="$ARCH" "$APPIMAGETOOL" --appimage-extract-and-run "$DIR" "$OUT/Afterglow-$ARCH.AppImage"
fi
(cd "$OUT" && sha256sum Afterglow-"$ARCH".*)
