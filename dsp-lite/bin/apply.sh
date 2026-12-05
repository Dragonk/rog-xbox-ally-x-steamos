#!/usr/bin/env bash
# Ally DSP render - utrzymuje dzialajacy lancuch Dolby bez trybu smart-filter.
#
# Dlaczego: na tym stosie (PipeWire 1.6.8 / WirePlumber 0.5.18) wdrozenie jako
# smart filter konczy sie passthrough (zmierzone: 0,00 dB w kazdym pasmie), a przy
# LV2_PATH ze spacja bez cudzyslowow graf w ogole sie nie laduje. Dlatego lancuch
# dziala jako klasyczny sink wirtualny: aplikacje -> allydsp_in -> DSP -> glosniki.
#
# Uruchamiany: przy starcie sesji (timer), po zmianie presetu (path unit) i po
# resume. Jest idempotentny: restartuje lancuch TYLKO gdy conf jest nieaktualny
# albo wezel nie zyje, zeby nie przerywac dzwieku bez potrzeby.
set -u
HOME_DIR="${HOME:-/home/deck}"
FIX="$HOME_DIR/ally-dsp-fix"
# Zrodlo konfiguracji: WLASNA kopia presetow. Plugin Ally DSP sluzy tylko do
# wygenerowania tuningu raz - pozniej nic go nie zmienia i nic nie moze nadpisac
# ustawien uzytkownika.
STATE_FILE="$FIX/preset.state"
OWN_PRESETS="$FIX/presets"
PLUGIN_ACTIVE="$HOME_DIR/homebrew/data/Ally DSP/active/chain.conf"
if [ -d "$OWN_PRESETS" ] && [ -f "$STATE_FILE" ]; then
  SRC="$OWN_PRESETS/$(cat "$STATE_FILE")/chain.conf"
else
  SRC="$PLUGIN_ACTIVE"
fi
OUT="$FIX/render.conf"
TARGET=${ALLYDSP_TARGET:-alsa_output.pci-0000_64_00.6.analog-stereo}
# Numer PCI karty zalezy od systemu/firmware (SteamOS vs CachyOS). Jesli
# zapisana nazwa nie istnieje, bierzemy pierwsze analogowe wyjscie.
if command -v pactl >/dev/null 2>&1 && ! pactl list short sinks 2>/dev/null | awk '{print $2}' | grep -qx "$TARGET"; then
  alt=$(pactl list short sinks 2>/dev/null | awk '$2 ~ /^alsa_output\./ && $2 !~ /hdmi|iec958/ {print $2; exit}')
  [ -n "$alt" ] && TARGET="$alt"
fi
IN_NODE=allydsp_in
OUT_NODE=allydsp_out
UNIT=ally-dsp.service
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

log() { echo "[$(date -Is)] $*"; }

# Jedno zrodlo prawdy: ~/ally-dsp-fix/state.json (zapisuje je dsp.sh).
# Zgodnosc wstecz: stare instalacje SteamOS mialy settings.json pluginu Ally DSP.
# Gdy OFF, lancuch nie dziala i dzwiek idzie prosto na glosniki.
STATE_JSON="$FIX/state.json"
LEVELER_FILE="$FIX/leveler.state"
LEVELER=on
if [ -f "$LEVELER_FILE" ]; then
  case "$(cat "$LEVELER_FILE" 2>/dev/null)" in
    off) LEVELER=off ;;
    *)   LEVELER=on ;;
  esac
fi
LEGACY_SETTINGS="$HOME_DIR/homebrew/settings/Ally DSP/settings.json"
enabled=1
if [ -f "$STATE_JSON" ]; then
  enabled=$(python3 -c "import json,sys;print(1 if json.load(open(sys.argv[1])).get('enabled',True) else 0)" "$STATE_JSON" 2>/dev/null || echo 1)
elif [ -f "$LEGACY_SETTINGS" ]; then
  enabled=$(python3 -c "import json,sys;print(1 if json.load(open(sys.argv[1])).get('enabled',True) else 0)" "$LEGACY_SETTINGS" 2>/dev/null || echo 1)
fi
if [ "$enabled" != "1" ]; then
  systemctl --user stop "$UNIT" 2>/dev/null
  pactl set-default-sink "$TARGET" 2>/dev/null
  exit 0
fi

[ -f "$SRC" ] || { log "brak $SRC - nic nie robie"; exit 0; }
mkdir -p "$FIX"

stale=0
if [ ! -f "$OUT" ]; then
  stale=1
elif [ "$SRC" -nt "$OUT" ]; then
  stale=1
else
  # Kluczowe: porownaj ZADANY preset z tym, co jest w render.conf. Kopie presetow
  # maja stary mtime, wiec sam mtime nie wykryje przelaczenia.
  desired=$(cat "$STATE_FILE" 2>/dev/null || echo "")
  current=$(grep -o 'preset=[a-z/]*' "$OUT" 2>/dev/null | head -1 | cut -d= -f2)
  if [ -n "$desired" ] && [ "$desired" != "$current" ]; then
    stale=1
  fi
  current_lvl=$(grep -o 'leveler=[a-z]*' "$OUT" 2>/dev/null | head -1 | cut -d= -f2)
  if [ "$current_lvl" != "$LEVELER" ]; then
    stale=1
  fi
fi

if [ "$stale" = 1 ]; then
  python3 - "$SRC" "$OUT" "$IN_NODE" "$OUT_NODE" "$TARGET" "$LEVELER" <<'PY' || exit 1
import re, sys
src, out, in_node, out_node, sink, leveler = sys.argv[1:7]
text = open(src).read()
text = text.replace('node.name = "effect_input.ally_dsp"', f'node.name = "{in_node}"')
text = text.replace('node.name = "effect_output.ally_dsp"', f'node.name = "{out_node}"')
text = text.replace('node.link-group = "ally_dsp"', 'node.link-group = "ally_dsp_render"')
# IR bierzemy z katalogu presetu zrodlowego (wlasna kopia), nie z active/
import os
own_ir = os.path.join(os.path.dirname(src), "ir.irs")
if os.path.isfile(own_ir):
    text = re.sub(r'filename = "[^"]*ir\.irs"', f'filename = "{own_ir}"', text)
text = text.replace("filter.smart = true", "filter.smart = false")
text = re.sub(r"\n\s*filter\.smart\.target = \{.*?\}", "", text, flags=re.S)

# Leveler = autogain (LSP). Wylaczenie usuwa wezel z grafu i przepina
# dialog -> regulator bezposrednio, bez zmiany reszty tuningu.
def strip_autogain(text):
    marker = 'name = "autogain"'
    i = text.find(marker)
    if i < 0:
        return text
    start = text.rfind("{", 0, i)
    depth = 0
    j = start
    while j < len(text):
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
            if depth == 0:
                break
        j += 1
    text = text[:start] + text[j + 1:]
    text = re.sub(r'output\s*=\s*"dialog:out_l"\s*input\s*=\s*"autogain:in_l"',
                  'output = "dialog:out_l" input = "reg:in_l"', text)
    text = re.sub(r'output\s*=\s*"dialog:out_r"\s*input\s*=\s*"autogain:in_r"',
                  'output = "dialog:out_r" input = "reg:in_r"', text)
    text = re.sub(r'\{\s*output\s*=\s*"autogain:out_[lr]"\s*input\s*=\s*"reg:in_[lr]"\s*\}', "", text)
    return text

if leveler == "off":
    text = strip_autogain(text)

text = text.replace(f'playback.props = {{\n                    node.name = "{out_node}"',
                    f'playback.props = {{\n                    node.name = "{out_node}"\n                    node.target = "{sink}"')
header = ("# Wygenerowane przez ~/ally-dsp-fix/apply.sh - nie edytuj recznie.\n"
          "# Zrodlo: active/chain.conf (plugin Ally DSP); roznica: brak smart-filter,\n"
          "# wlasne nazwy wezlow, jawne wyjscie na sink fizyczny.\n"
          f"# leveler={leveler}\n")
open(out, "w").write(header + text)
PY
  log "render.conf przeliczony z presetu (leveler=$LEVELER)"
fi

# (re)start tylko gdy trzeba - inaczej tylko pilnujemy linkow
if [ "$stale" = 1 ] || ! systemctl --user is-active --quiet "$UNIT"; then
  systemctl --user restart "$UNIT"
  sleep 3
fi

link_out() {
  local port
  for ch in FL FR; do
    port="output_$ch"
    pw-link "$OUT_NODE:$port" "$TARGET:playback_$ch" 2>/dev/null
  done
}

if ! pw-dump 2>/dev/null | grep -q "$OUT_NODE"; then
  log "wezel $OUT_NODE nie zyje - restart"
  systemctl --user restart "$UNIT"
  sleep 3
fi

link_out
sleep 1
if ! pw-link -l 2>/dev/null | grep -q "$TARGET:playback_FL"; then
  link_out
fi

# --- CachyOS/Bazzite: systemowy filter-chain (sink "ROG Ally/X") ------------
# CachyOS dostarcza konfiguracje z Bazzite: wirtualny sink "ROG Ally/X" z
# konwolwerem. Jego wyjscie ("ROG Ally/X corrected") jest zwyklym strumieniem,
# ktory dawniejszy streams.sh przenosil do naszego allydsp_in. Efekt: dzwiek
# przechodzil przez DWA DSP (najpierw obcy konwolwer, potem nasz) i brzmial
# gorzej niz bez zadnego. Na CachyOS odpinamy to wyjscie od naszego wejscia.
has_distro_filter() {
  [ -e /etc/pipewire/pipewire.conf.d/filter-chain.conf ] && return 0
  pw-link -l 2>/dev/null | grep -q "ROG Ally/X corrected:output_FL"
}
if has_distro_filter; then
  for ch in FL FR; do
    pw-link -d "ROG Ally/X corrected:output_$ch" "$IN_NODE:playback_$ch" 2>/dev/null || true
    # Jesli ktos wybierze sink "ROG Ally/X", niech przynajmniej gra (sam
    # konwolwer) zamiast zostawiac odpięte wyjscie.
    pw-link "ROG Ally/X corrected:output_$ch" "$TARGET:playback_$ch" 2>/dev/null || true
  done
fi

if pactl list short sinks | grep -q "$IN_NODE"; then
  # Wejscie lancucha na 100%: skrecenie PRZED DSP leveler by skompensowal,
  # a glosnosc ma byc regulowana za lancuchem (sink fizyczny).
  pactl set-sink-volume "$IN_NODE" 100% 2>/dev/null
  pactl set-sink-mute "$IN_NODE" 0 2>/dev/null
  # Domyslny sink to GLOSNIK, nie wezel lancucha: klawisze glosnosci maja
  # dzialac za DSP (inaczej leveler kompensuje skrecenie i glosnosc "nie dziala").
  current=$(pactl get-default-sink 2>/dev/null)
  [ "$current" = "$TARGET" ] || pactl set-default-sink "$TARGET"
  log "ok: lancuch zyje, domyslny sink = $TARGET (glosnosc za DSP), wejscie = $IN_NODE"
else
  log "UWAGA: brak wezla $IN_NODE"
fi

# Mikrofon: jesli uzytkownik go wlaczyl, a modul zniknal (restart PipeWire,
# aktualizacja), odtwarzamy go przy najblizszym przebiegu timera.
if [ "$(cat "$FIX/mic.state" 2>/dev/null || echo on)" = "on" ] \
   && ! pactl list short modules 2>/dev/null | grep -q module-echo-cancel; then
  [ -x "$FIX/mic.sh" ] && "$FIX/mic.sh" apply >/dev/null 2>&1
fi
