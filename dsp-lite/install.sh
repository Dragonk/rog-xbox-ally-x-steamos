#!/usr/bin/env bash
# Ally Audio installer: audio + microphone enhancement on native PipeWire, no EasyEffects.
# Installs: scripts, systemd user units, Decky plugin, Plasma applet.
# Prerequisite: a tuning set in ~/ally-dsp-fix/presets (15 presets + ir.irs) and the
# LSP bundle in ~/ally-dsp-fix/lv2. Both are derived from the official ASUS package and
# are therefore NOT redistributed here - see README ("Where the tuning comes from").
set -euo pipefail
SELF=$(cd "$(dirname "$0")" && pwd)
FIX="$HOME/ally-dsp-fix"
PLUGIN_SRC="$SELF/decky-plugin"
PLUGIN_DIR="$HOME/homebrew/plugins/ally-audio"

# Zasoby sa w repo: kopiujemy je, wiec instalacja nie wymaga zadnego kroku recznego.
install -d "$FIX"
if [ -d "$SELF/presets" ]; then
  rm -rf "$FIX/presets"; cp -a "$SELF/presets" "$FIX/presets"
else
  [ -d "$FIX/presets" ] || { echo "missing presets (see dsp-lite/NOTICE.md)" >&2; exit 1; }
fi
if [ -d "$SELF/lv2/lsp-plugins.lv2" ]; then
  rm -rf "$FIX/lv2"; cp -a "$SELF/lv2" "$FIX/lv2"
else
  [ -d "$FIX/lv2/lsp-plugins.lv2" ] || { echo "missing LSP bundle" >&2; exit 1; }
fi
[ -f "$FIX/preset.state" ] || echo "movie/balanced" > "$FIX/preset.state"
[ -f "$FIX/leveler.state" ] || echo "on" > "$FIX/leveler.state"

echo "1/6 scripts"
install -d "$FIX"
install -m 755 "$SELF/bin/apply.sh" "$SELF/bin/dsp.sh" "$SELF/bin/mic.sh" "$SELF/bin/streams.sh" "$FIX/"
[ -f "$SELF/fix-distro.sh" ] && install -m 755 "$SELF/fix-distro.sh" "$FIX/" || true
install -d "$HOME/.local/bin"
ln -sf "$FIX/dsp.sh" "$HOME/.local/bin/dsp"

echo "2/6 chain unit"
install -d "$HOME/.config/systemd/user"
install -m 644 "$SELF/units/ally-dsp.service" "$HOME/.config/systemd/user/"

echo "3/6 helper units"
install -m 644 "$SELF/units/ally-dsp-apply.service" "$SELF/units/ally-dsp-apply.path" \
               "$SELF/units/ally-dsp-apply.timer" "$SELF/units/ally-dsp-mic.service" \
               "$SELF/units/ally-dsp-streams.service" "$HOME/.config/systemd/user/"

echo "4/6 zgodnosc dystrybucji"
# CachyOS (i Bazzite) dostarczaja wlasny filter-chain "ROG Ally/X" z Bazzite.
# Na tym sprzecie jego node.target wskazuje nieistniejaca karte, a wyjscie
# trafialo kiedys do naszego lancucha - dwa DSP naraz. Wylaczamy go odwracalnie.
. /etc/os-release 2>/dev/null || true
DISTRO_ID="${ID:-} ${ID_LIKE:-}"
CONFLICT=/etc/pipewire/pipewire.conf.d/filter-chain.conf
case " $DISTRO_ID " in
  *cachyos*|*bazzite*)
    if [ -e "$CONFLICT" ]; then
      echo "  wykryto systemowy filter-chain ($CONFLICT) - wylaczam"
      if sudo -n mv "$CONFLICT" "$CONFLICT.disabled-by-ally-audio" 2>/dev/null \
         || sudo mv "$CONFLICT" "$CONFLICT.disabled-by-ally-audio"; then
        systemctl --user restart pipewire.service wireplumber.service pipewire-pulse.service 2>/dev/null || true
        sleep 2
      else
        echo "  UWAGA: brak uprawnien. Uruchom recznie:"
        echo "    sudo mv $CONFLICT $CONFLICT.disabled-by-ally-audio"
      fi
    else
      echo "  brak konfliktowego lancucha"
    fi
    ;;
  *)
    echo "  ${DISTRO_ID:-nieznana dystrybucja} - nic do zmiany"
    ;;
esac

systemctl --user daemon-reload
systemctl --user enable --now ally-dsp.service ally-dsp-apply.path ally-dsp-apply.timer \
                            ally-dsp-mic.service ally-dsp-streams.service

echo "5/6 Decky plugin"
if [ -d "$HOME/homebrew/plugins" ]; then
  sudo mkdir -p "$PLUGIN_DIR/dist"
  sudo cp "$PLUGIN_SRC/plugin.json" "$PLUGIN_SRC/package.json" "$PLUGIN_SRC/main.py" "$PLUGIN_DIR/"
  sudo cp "$PLUGIN_SRC/dist/index.js" "$PLUGIN_DIR/dist/"
  sudo chown -R "$USER:$USER" "$PLUGIN_DIR"
  sudo systemctl restart plugin_loader || true
else
  echo "  Decky not found, skipping (the CLI and the applet still work)"
fi

echo "6/6 Plasma applet"
if [ -d "$HOME/.local/share/plasma" ]; then
  install -d "$HOME/.local/share/plasma/plasmoids"
  cp -r "$SELF/plasma/org.deck.allydsp" "$HOME/.local/share/plasma/plasmoids/"
  systemctl --user restart plasma-plasmashell.service || true
fi

"$FIX/apply.sh" || true
echo
echo "Done. Use 'dsp on|off|status|preset <profile> <voicing>' or the Decky panel / tray applet."
