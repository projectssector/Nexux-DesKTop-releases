#!/bin/sh
# Nexux Desktop for Linux (x86_64): Ubuntu, Mint, Kali, Debian, Arch, Fedora.
#   Install, and update later (same command):  curl -fsSL https://raw.githubusercontent.com/projectssector/Nexux-DesKTop-releases/main/install.sh | sudo sh
#   Remove:            curl -fsSL https://raw.githubusercontent.com/projectssector/Nexux-DesKTop-releases/main/install.sh | sudo sh -s -- --uninstall
# DESTDIR=dir and NEXUX_TARBALL=file install a local build into a test folder (no root, no packages).
set -eu

URL=https://github.com/projectssector/Nexux-DesKTop-releases/releases/latest/download/nexux-desktop-linux-x64.tar.gz
ROOT=${DESTDIR:-}
APP=$ROOT/opt/nexux-desktop
BIN=$ROOT/usr/local/bin/nexux-desktop
MENU=$ROOT/usr/share/applications/nexux-desktop.desktop
AUTOSTART=$ROOT/etc/xdg/autostart/nexux-desktop.desktop
ICON=$ROOT/usr/share/pixmaps/nexux-desktop.png

die() { echo "nexux: $*" >&2; exit 1; }

# stdin is the script itself when piped into sh, so package managers must not read it
deps() {
    if command -v apt-get >/dev/null; then
        apt-get update </dev/null || true
        apt-get install -y libx11-6 libice6 libsm6 libfontconfig1 fontconfig fonts-dejavu-core fonts-noto-color-emoji libnotify-bin xdg-utils libglib2.0-bin </dev/null
    elif command -v pacman >/dev/null; then
        pacman -S --needed --noconfirm libx11 libice libsm fontconfig ttf-dejavu noto-fonts-emoji libnotify xdg-utils glib2 </dev/null ||
            die "pacman failed. Update the system first (sudo pacman -Syu), then run this again."
    elif command -v dnf >/dev/null; then
        dnf install -y libX11 libICE libSM fontconfig dejavu-sans-fonts google-noto-color-emoji-fonts libnotify xdg-utils glib2 </dev/null
    else
        echo "nexux: unknown package manager. Install libX11, libICE, libSM and fontconfig yourself."
    fi
}

# process ids of the copy installed at $APP that are running now
running() {
    for p in $(pgrep -x nexux-desktop 2>/dev/null); do
        case "$(readlink "/proc/$p/exe" 2>/dev/null)" in "$APP/nexux-desktop"*) echo "$p" ;; esac
    done
}

# quits every running copy (it saves and shows the desktop icons again); with a folder, remembers who ran it
stop() {
    for p in $(running); do
        if [ -n "${1:-}" ]; then
            ps -o user= -p "$p" | tr -d ' ' >"$1/$p.user"
            cp "/proc/$p/environ" "$1/$p.env"
        fi
        kill "$p" 2>/dev/null || true
    done
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        [ -n "$(running)" ] || return 0
        sleep 1
    done
}

# reopens it for the same users, with the environment (display, session bus) it had
restart() {
    for f in "$1"/*.env; do
        [ -f "$f" ] || continue
        user=$(cat "${f%.env}.user")
        as=""
        [ "$user" = "$(id -un)" ] || as="runuser -u $user --"
        $as xargs -0 sh -c 'exe=$1; shift; env -i "$@" setsid "$exe" >/dev/null 2>&1 </dev/null &' sh "$APP/nexux-desktop" <"$f" ||
            echo "nexux: start it again from your app menu."
    done
}

# everything runs from main, so a half-downloaded script does nothing
main() {
    [ -n "$ROOT" ] || [ "$(id -u)" = 0 ] || die "run with sudo"

    if [ "${1:-}" = --uninstall ]; then
        stop
        rm -rf "$APP"
        rm -f "$BIN" "$MENU" "$AUTOSTART" "$ICON"
        echo "Removed. Your layout and notes are still in ~/.config/NexuxDesktop."
        return
    fi

    [ "$(uname -m)" = x86_64 ] || die "only x86_64 is built so far (this is $(uname -m))"
    [ -n "$ROOT" ] || deps

    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    if [ -n "${NEXUX_TARBALL:-}" ]; then
        cp "$NEXUX_TARBALL" "$tmp/app.tar.gz"
    elif command -v curl >/dev/null; then
        curl -fsSL "$URL" -o "$tmp/app.tar.gz" || die "download failed: $URL"
    else
        wget -qO "$tmp/app.tar.gz" "$URL" || die "download failed: $URL"
    fi
    tar -xzf "$tmp/app.tar.gz" -C "$tmp"

    old=""
    [ ! -x "$APP/nexux-desktop" ] || old=$("$APP/nexux-desktop" --version 2>/dev/null || echo "an older version")
    mkdir "$tmp/running"
    stop "$tmp/running" # only now, with the download in hand
    install -Dm755 "$tmp/nexux-desktop" "$APP/nexux-desktop"
    install -Dm644 "$tmp/nexux.png" "$ICON"
    mkdir -p "$(dirname "$BIN")" "$(dirname "$MENU")" "$(dirname "$AUTOSTART")"
    ln -sfn /opt/nexux-desktop/nexux-desktop "$BIN"
    cat >"$MENU" <<EOF
[Desktop Entry]
Type=Application
Name=Nexux Desktop
Comment=Desktop boxes, notes and folder portals
Exec=/opt/nexux-desktop/nexux-desktop
Icon=nexux-desktop
Terminal=false
Categories=Utility;
EOF
    cp "$MENU" "$AUTOSTART"
    if [ -n "$old" ]; then
        echo "Updated from $old to $("$APP/nexux-desktop" --version). Your boxes, notes and settings are kept."
        restart "$tmp/running"
    else
        echo "Installed. Start it from your app menu or run: nexux-desktop (it also starts at every sign-in)."
    fi
}

main "$@"
