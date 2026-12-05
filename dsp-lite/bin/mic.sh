#!/usr/bin/env bash
# Mikrofon: WebRTC noise suppression + AGC + high-pass (modul echo-cancel).
# Stan trzymany w mic.state, zeby przetrwal restart i aktualizacje.
set -u
HOME_DIR="${HOME:-/home/deck}"
FIX="$HOME_DIR/ally-dsp-fix"
STATE="$FIX/mic.state"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
RAW_SRC=alsa_input.pci-0000_64_00.6.analog-stereo
PHYS=alsa_output.pci-0000_64_00.6.analog-stereo

if command -v pactl >/dev/null 2>&1 && ! pactl list short sinks 2>/dev/null | awk '{print $2}' | grep -qx "$PHYS"; then
  alt=$(pactl list short sinks 2>/dev/null | awk '$2 ~ /^alsa_output\./ && $2 !~ /hdmi|iec958/ {print $2; exit}')
  [ -n "$alt" ] && PHYS="$alt"
fi

# Nazwa surowego zrodla zalezy od karty PCI (SteamOS vs CachyOS), a dawniej
# wpisana byla bledna nazwa "alsa_loopback_device...", ktora nie istnieje.
raw_source() {
  local s
  s=$(pactl list short sources 2>/dev/null | awk '$2 ~ /^alsa_input\./ && $2 !~ /monitor$/ {print $2; exit}')
  [ -n "$s" ] && echo "$s" || echo "$RAW_SRC"
}
RAW_SRC=$(raw_source)

loaded() { pactl list short modules 2>/dev/null | grep -q module-echo-cancel; }

# Strumien referencyjny modulu (echo-cancel-playback) potrafi zostac
# przywrocony na allydsp_in przez module-stream-restore. Wymuszamy fizyczny
# glosnik, zeby referencja AEC byla tym, co naprawde gra.
move_ec_playback() {
  local idx
  idx=$(pactl -f json list sink-inputs 2>/dev/null | python3 -c '
import json, sys
try:
    items = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for i in items:
    if (i.get("properties") or {}).get("node.name") == "echo-cancel-playback":
        print(i.get("index"))
        break
')
  [ -n "$idx" ] && pactl move-sink-input "$idx" "$PHYS" 2>/dev/null
}

mic_on() {
  echo on > "$STATE"
  if ! loaded; then
    # Gdy zostalo wybrane inne zrodlo niz surowy mikrofon, modul i tak bierze
    # domyslne zrodlo - dlatego przed zaladowaniem ustawiamy je jawnie.
    pactl set-default-source "$RAW_SRC" 2>/dev/null
    pactl load-module module-echo-cancel source_name=AllyMic \
      source_master="$RAW_SRC" sink_master="$PHYS" aec_method=webrtc \
      "aec_args=noise_suppression=1 digital_gain_control=1 high_pass_filter=1" >/dev/null 2>&1
    sleep 1
    move_ec_playback
  fi
  pactl set-default-source AllyMic 2>/dev/null
  echo "MIC: ON  (WebRTC NS + AGC + high-pass, zrodlo: AllyMic)"
}

mic_off() {
  echo off > "$STATE"
  for m in $(pactl list short modules 2>/dev/null | awk '/module-echo-cancel/ {print $1}'); do
    pactl unload-module "$m" 2>/dev/null
  done
  pactl set-default-source "$RAW_SRC" 2>/dev/null
  echo "MIC: OFF (surowy mikrofon: $RAW_SRC)"
}

case "${1:-status}" in
  on) mic_on ;;
  off) mic_off ;;
  apply) [ "$(cat "$STATE" 2>/dev/null || echo on)" = "on" ] && mic_on || mic_off ;;
  status)
    echo "  stan:   $(cat "$STATE" 2>/dev/null || echo on)"
    echo "  modul:  $(loaded && echo zaladowany || echo brak)"
    echo "  surowy: $RAW_SRC"
    echo "  domyslne zrodlo: $(pactl get-default-source 2>/dev/null)"
    ;;
  *) echo "uzycie: mic.sh on|off|apply|status" >&2; exit 1 ;;
esac
