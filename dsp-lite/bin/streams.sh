#!/usr/bin/env bash
# Przenosi strumienie aplikacji na wejscie lancucha Ally DSP.
# Domyslny sink pozostaje FIZYCZNY, wiec klawisze glosnosci i OSD Steam reguluja
# glosnosc ZA lancuchem - leveler nie kompensuje skrecenia.
#
# Czego NIE przenosimy: wlasnych wezlow DSP oraz wyjsc innych lancuchow
# (np. systemowego filter-chain "ROG Ally/X" z CachyOS/Bazzite). Przeniesienie
# ich do allydsp_in przetwarzalo by dzwiek dwa razy.
#
# Routing jest zdarzeniowy (pactl subscribe), z fallbackiem co 5 s. Dzieki temu
# nowy strumien trafia do lancucha od razu, a w spoczynku nie ma odpytywania.
set -u
HOME_DIR="${HOME:-/home/deck}"
FIX="$HOME_DIR/ally-dsp-fix"
STATE_JSON="$FIX/state.json"
LEGACY_SETTINGS="$HOME_DIR/homebrew/settings/Ally DSP/settings.json"
IN_NODE=allydsp_in
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

state_enabled() {
  local f="$STATE_JSON"
  [ -f "$f" ] || f="$LEGACY_SETTINGS"
  [ -f "$f" ] || return 0
  ! grep -q '"enabled"[[:space:]]*:[[:space:]]*false' "$f"
}

route_once() {
  local in_id
  state_enabled || return 0

  in_id=$(pactl list short sinks 2>/dev/null | awk -v n="$IN_NODE" '$2==n {print $1; exit}')
  [ -n "$in_id" ] || return 0

  pactl list sink-inputs 2>/dev/null | awk '
    /^Sink Input #/ {
      idx = $0; sub(/^Sink Input #/, "", idx)
      sink = ""; node = ""; media = ""
    }
    /^\tSink: / {
      sink = $0; sub(/^\tSink: /, "", sink)
    }
    /^\t\tnode\.name = / {
      node = $0; sub(/^\t\tnode\.name = /, "", node); gsub(/"/, "", node)
    }
    /^\t\tmedia\.name = / {
      media = $0; sub(/^\t\tmedia\.name = /, "", media); gsub(/"/, "", media)
    }
    /^$/ {
      if (idx != "") printf "%s\t%s\t%s\t%s\n", idx, sink, node, media
      idx = ""; sink = ""; node = ""; media = ""
    }
    END {
      if (idx != "") printf "%s\t%s\t%s\t%s\n", idx, sink, node, media
    }
  ' | while IFS=$'\t' read -r idx sink node media; do
      [ -n "$idx" ] || continue
      [ "$sink" = "$in_id" ] && continue
      case "$node" in
        allydsp_out|"ROG Ally/X corrected"|echo-cancel-playback|echo-cancel-capture|effect_*|alsa_loopback*)
          continue ;;
      esac
      case "$media" in
        "Ally DSP:"*|"Echo-Cancel"*) continue ;;
      esac
      pactl move-sink-input "$idx" "$IN_NODE" >/dev/null 2>&1
    done
}

while true; do
  route_once
  # Nasluchujemy zdarzen; timeout zapewnia, ze po restarcie PipeWire albo po
  # wlaczeniu DSP istniejace strumienie tez zostana przeciagniete.
  timeout 5 pactl subscribe 2>/dev/null | while IFS= read -r line; do
    case "$line" in
      *sink-input*)
        route_once
        ;;
    esac
  done
done
