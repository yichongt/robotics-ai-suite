#!/usr/bin/env bash
# Runs ON a class machine as the user who sits in front of it: Chinese input for the chat page.
# Installs Intelligent Pinyin (ibus-libpinyin) and makes it the DEFAULT input source, US keyboard second. Safe to run again. Needs passwordless sudo.
# Typing: Shift switches Chinese/English inside the input method (needed for "x=-2.0"); Super+Space switches input sources.
# Undo: gsettings reset org.gnome.desktop.input-sources sources ; sudo apt-get remove ibus-libpinyin
set -uo pipefail
if ! dpkg -s ibus-libpinyin >/dev/null 2>&1; then
  sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-upgrade -o DPkg::Lock::Timeout=900 ibus-libpinyin >/tmp/setup_ime_apt.$(id -un).log 2>&1 || { echo "FAILED: apt install ibus-libpinyin (see /tmp/setup_ime_apt.$(id -un).log)"; tail -3 /tmp/setup_ime_apt.$(id -un).log; exit 1; }
fi
U=$(id -u); export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$U/bus"
# display variables of the logged-in desktop session (the ibus CLI talks to the daemon of that session)
while IFS='=' read -r k v; do case "$k" in DISPLAY|WAYLAND_DISPLAY|XAUTHORITY) export "$k=$v" ;; esac; done < <(systemctl --user show-environment 2>/dev/null)
SRC="[('ibus', 'libpinyin'), ('xkb', 'us')]"
if [ -S "/run/user/$U/bus" ]; then gsettings set org.gnome.desktop.input-sources sources "$SRC" && gsettings set org.gnome.desktop.input-sources current 0 && gsettings set org.gnome.desktop.input-sources mru-sources "$SRC"
else dconf write /org/gnome/desktop/input-sources/sources "$SRC"; echo "(no user session bus: wrote the dconf database directly)"; fi
ibus write-cache >/dev/null 2>&1; timeout 15 ibus restart >/dev/null 2>&1; sleep 3
echo "sources now : $(gsettings get org.gnome.desktop.input-sources sources 2>&1 | head -1)"
echo "engine known: $(timeout 8 ibus list-engine 2>/dev/null | grep -i libpinyin | tr -s ' ' | head -1)"
timeout 8 ibus engine libpinyin >/dev/null 2>&1; sleep 2
echo "engine run  : $(timeout 5 ibus engine 2>&1 | head -1)  process: $(pgrep -c -f 'ibus-engine-libpinyin')"
echo SETUP_IME_DONE
