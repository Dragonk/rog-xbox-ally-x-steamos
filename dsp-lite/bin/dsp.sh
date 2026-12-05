#!/usr/bin/env bash
# Ally DSP - przelacznik i stan.
#
# Stan trzymamy we WLASNYM pliku ~/ally-dsp-fix/state.json. Dawniej byl to
# settings.json pluginu "Ally DSP", ale ten plugin istnieje tylko na SteamOS
# (na CachyOS/Bazzite instalowana jest nowsza wersja "ally-audio"), wiec
# przelacznik ON/OFF po prostu nie mial gdzie zapisac stanu.
#
# Uzycie: dsp on|off|toggle|status|json|preset|mic|leveler
set -u
HOME_DIR="${HOME:-/home/deck}"
FIX="$HOME_DIR/ally-dsp-fix"
STATE_JSON="$FIX/state.json"
LEVELER_FILE="$FIX/leveler.state"
LEGACY_SETTINGS="$HOME_DIR/homebrew/settings/Ally DSP/settings.json"
PHYS=alsa_output.pci-0000_64_00.6.analog-stereo
UNIT=ally-dsp.service
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

# Ten sam sprzet, ale nazwa sinka zalezy od numeru PCI - na CachyOS/SteamOS
# moze sie roznic, wiec wtedy bierzemy pierwsze analogowe wyjscie.
if command -v pactl >/dev/null 2>&1 && ! pactl list short sinks 2>/dev/null | awk '{print $2}' | grep -qx "$PHYS"; then
  alt=$(pactl list short sinks 2>/dev/null | awk '$2 ~ /^alsa_output\./ && $2 !~ /hdmi|iec958/ {print $2; exit}')
  [ -n "$alt" ] && PHYS="$alt"
fi

# jezyk: PL gdy system po polsku, inaczej EN
case "${LANG:-}${LC_ALL:-}${LANGUAGE:-}" in
  pl*) L=pl ;;
  *)   L=en ;;
esac
t() { [ "$L" = pl ] && echo "$1" || echo "$2"; }

os_id() {
  [ -r /etc/os-release ] || { echo unknown; return; }
  ( . /etc/os-release 2>/dev/null; printf '%s' "${ID:-${NAME:-unknown}}" )
}

# Plugin Decky zmienil nazwe ("Ally DSP" -> "ally-audio"), a stara wersja miala
# CLI w py_modules/allydsp. Wywolujemy je tylko, gdy naprawde istnieje.
plugin_cli() {
  local P=""
  local c
  for c in "$HOME_DIR/homebrew/plugins/Ally DSP" "$HOME_DIR/homebrew/plugins/ally-audio"; do
    if [ -d "$c/py_modules/allydsp" ]; then P="$c"; break; fi
  done
  [ -n "$P" ] || return 0
  ( cd "$P" && PYTHONPATH=py_modules ALLYDSP_PLUGIN_DIR="$P" DECKY_USER_HOME="$HOME_DIR" \
    DECKY_USER="$(id -un)" timeout 120 python3 -m allydsp.cli "$@" >/dev/null 2>&1 )
}

set_enabled() { # $1 = true|false
  mkdir -p "$FIX"
  python3 - "$STATE_JSON" "$1" "$LEGACY_SETTINGS" <<'PY'
import json, os, sys
primary, value, legacy = sys.argv[1], sys.argv[2] == "true", sys.argv[3]
data = {}
if os.path.exists(primary):
    try:
        data = json.load(open(primary))
    except Exception:
        data = {}
data["enabled"] = value
tmp = primary + ".tmp"
with open(tmp, "w") as fh:
    json.dump(data, fh, indent=2)
os.replace(tmp, primary)
# Zgodnosc ze starym pluginem "Ally DSP" (SteamOS): jesli jego katalog istnieje,
# utrzymujemy tez jego plik, zeby oba interfejsy pokazywaly ten sam stan.
if os.path.isdir(os.path.dirname(legacy)):
    old = {}
    try:
        old = json.load(open(legacy))
    except Exception:
        old = {}
    old["enabled"] = value
    tmp2 = legacy + ".tmp"
    with open(tmp2, "w") as fh:
        json.dump(old, fh, indent=2)
    os.replace(tmp2, legacy)
PY
}

get_enabled() {
  local f="$STATE_JSON"
  [ -f "$f" ] || f="$LEGACY_SETTINGS"
  [ -f "$f" ] || { echo true; return; }
  python3 -c "import json,sys;print('true' if json.load(open(sys.argv[1])).get('enabled',True) else 'false')" "$f" 2>/dev/null || echo true
}

get_preset() { grep -o 'preset=[a-z/]*' "$FIX/render.conf" 2>/dev/null | head -1 | cut -d= -f2; }

get_leveler() {
  case "$(cat "$LEVELER_FILE" 2>/dev/null || echo on)" in
    off) echo off ;;
    *)   echo on ;;
  esac
}
set_leveler() { # $1 = on|off
  printf '%s\n' "$1" > "$LEVELER_FILE"
}

apply() { "$FIX/apply.sh" >/dev/null 2>&1; }

case "${1:-status}" in
  on)
    set_enabled true; plugin_cli enable; apply
    echo "$(t 'Ally DSP: WŁĄCZONY' 'Ally DSP: ON')"
    ;;
  off)
    set_enabled false; plugin_cli disable; apply
    echo "$(t 'Ally DSP: WYŁĄCZONY' 'Ally DSP: OFF')"
    ;;
  toggle)
    if [ "$(get_enabled)" = "true" ]; then exec "$0" off; else exec "$0" on; fi
    ;;
  status)
    if [ "$(get_enabled)" = "true" ]; then
      echo "$(t 'Ally DSP: WŁĄCZONY' 'Ally DSP: ON')"
    else
      echo "$(t 'Ally DSP: WYŁĄCZONY' 'Ally DSP: OFF')"
    fi
    echo "  $(t 'system' 'system'):  $(os_id)"
    echo "  $(t 'preset' 'preset'):  $(get_preset)"
    echo "  $(t 'leveler' 'leveler'): $(get_leveler)"
    echo "  $(t 'wyjście' 'output'): $(pactl get-default-sink 2>/dev/null)"
    echo "  $(t 'głośność' 'volume'): $(pactl get-sink-volume "$PHYS" 2>/dev/null | head -1 | grep -o '[0-9]*%' | head -1)"
    ;;
  preset)
    prof="${2:-}"; voix="${3:-}"
    if [ -z "$prof" ] || [ -z "$voix" ]; then echo "uzycie: dsp preset <game|dynamic|movie|music|voice> <balanced|detailed|warm>" >&2; exit 1; fi
    # Wlasny stan + wlasna kopia presetu: plugin Ally DSP nie jest dotykany,
    # wiec nie moze nadpisac ustawien uzytkownika.
    if [ ! -f "$FIX/presets/$prof/$voix/chain.conf" ]; then
      echo "brak presetu $prof/$voix" >&2; exit 1
    fi
    printf '%s/%s\n' "$prof" "$voix" > "$FIX/preset.state"
    apply
    echo "$(t 'Preset' 'Preset'): $prof / $voix"
    ;;
  mic)
    exec "$FIX/mic.sh" "${2:-status}"
    ;;
  leveler)
    case "${2:-status}" in
      on)
        set_leveler on; apply
        echo "$(t 'Wyrównywanie głośności: WŁĄCZONE' 'Volume leveler: ON')"
        ;;
      off)
        set_leveler off; apply
        echo "$(t 'Wyrównywanie głośności: WYŁĄCZONE' 'Volume leveler: OFF')"
        ;;
      toggle)
        if [ "$(get_leveler)" = "on" ]; then exec "$0" leveler off; else exec "$0" leveler on; fi
        ;;
      status)
        echo "$(t 'leveler' 'leveler'): $(get_leveler)"
        ;;
      *)
        echo "uzycie: dsp leveler on|off|toggle|status" >&2; exit 1 ;;
    esac
    ;;
  json)
    en=$(get_enabled); pr=$(get_preset) || pr=""
    # "active" = lancuch zyje i jest wlaczony; routing robi sie przez przenoszenie
    # strumieni, wiec domyslny sink pozostaje fizyczny i nie jest wyznacznikiem.
    if [ "$en" = "true" ] && systemctl --user is-active --quiet "$UNIT"; then st=1; else st=0; fi
    mic=$(cat "$FIX/mic.state" 2>/dev/null || echo on)
    printf '{"enabled":%s,"active":%s,"preset":"%s","lang":"%s","mic":"%s","leveler":"%s","os":"%s"}\n' \
      "$en" "$st" "${pr:-game/balanced}" "$L" "$mic" "$(get_leveler)" "$(os_id)"
    ;;
  *)
    echo "uzycie: dsp on|off|toggle|status|json|preset|mic|leveler" >&2; exit 1 ;;
esac
