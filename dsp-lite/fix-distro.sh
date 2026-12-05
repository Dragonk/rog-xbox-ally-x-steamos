#!/usr/bin/env bash
# Wylacza systemowy filter-chain CachyOS/Bazzite ("ROG Ally/X").
#
# Po co: CachyOS dostarcza konfiguracje z Bazzite, ktorej node.target wskazuje
# nieistniejaca karte (pci-0000_09_00.6) na ROG Xbox Ally X. Wirtualny sink
# "ROG Ally/X" jest zbedny, a jego wyjscie potrafi wejsc w lancuch Ally DSP.
# Ally DSP radzi sobie z tym w locie, ale czyste wylaczenie usuwa node z UI.
#
# Odwracalne: plik zostaje przeniesiony, nie usuniety.
set -euo pipefail
CONF=/etc/pipewire/pipewire.conf.d/filter-chain.conf
BACKUP="$CONF.disabled-by-ally-audio"

if [ ! -e "$CONF" ]; then
  echo "Brak $CONF - nic do zrobienia."
  exit 0
fi

sudo mv "$CONF" "$BACKUP"
echo "Przeniesiono: $CONF -> $BACKUP"
systemctl --user restart pipewire.service wireplumber.service pipewire-pulse.service 2>/dev/null || true
echo "PipeWire zrestartowany. Aby przywrocic: sudo mv $BACKUP $CONF"
