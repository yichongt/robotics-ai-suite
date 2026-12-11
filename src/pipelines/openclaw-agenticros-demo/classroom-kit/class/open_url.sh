#!/usr/bin/env bash
# Open a URL (or file:// page) in a browser that REALLY works on this machine. One place for the chat page and the training-video page.
#  * the user's default browser wins (xdg-settings); Chrome/Chromium are started with --no-first-run (a new user otherwise gets a first-run "Welcome"
#    dialog and no browser window until it is clicked away)
#  * no default registered (xdg-open would fall back to `gio open` and show nothing): first working of firefox, chrome, chromium, epiphany
#  * Ubuntu's firefox is a stub for the snap: it is skipped when snapd is not running (the controller: snapd inactive -> "timeout waiting for snap system profiles")
#  * setsid -f: the browser must not belong to the icon's terminal, closing that window must not close the page
URL="${1:?usage: open_url.sh <url>}"
run(){ if [ -n "${OPEN_URL_DRYRUN:-}" ]; then echo "would run: $*"; else setsid -f "$@" >/dev/null 2>&1 </dev/null; fi; }   # OPEN_URL_DRYRUN=1: only print the choice
chrome_run(){ for b in google-chrome google-chrome-stable chromium-browser chromium; do command -v "$b" >/dev/null 2>&1 && { run "$b" --no-first-run --no-default-browser-check "$URL"; return 0; }; done; return 1; }
firefox_ok(){ command -v firefox >/dev/null 2>&1 || return 1; if [ -x /snap/bin/firefox ]; then systemctl is-active --quiet snapd.socket 2>/dev/null; else return 0; fi; }
def=$(timeout 8 xdg-settings get default-web-browser 2>/dev/null | head -1)
case "${def,,}" in
  *chrome*|*chromium*) chrome_run && exit 0 ;;
  "") ;;
  *) run xdg-open "$URL"; exit 0 ;;
esac
firefox_ok && { run firefox "$URL"; exit 0; }
chrome_run && exit 0
for b in epiphany-browser epiphany; do command -v "$b" >/dev/null 2>&1 && { run "$b" "$URL"; exit 0; }; done
echo "no usable browser found" >&2; exit 1
