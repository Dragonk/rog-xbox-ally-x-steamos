# Decky Ally RGB — Hardware RGB Control for RC73XA

Dedicated **Decky Loader** plugin for full hardware RGB control on the **ASUS ROG Xbox Ally X (RC73XA)** (`0B05:1B4C`) and the **ROG Ally** family. The plugin lives in this repository under [`decky-plugin/`](decky-plugin/) and is released from here with `rgb-v*` tags.

## Features

- **Direct HID + sysfs control:** Communicates with the controller (`0B05:1B4C`) over HID usage page `0xFF31:0x0079` (found by parsing `/sys/class/hidraw/*/device/report_descriptor`), sends numbered **FEATURE** reports (`0x5D` for Aura effects/brightness, `0x5A` for xpad LED power/set_leds) via `HIDIOCSFEATURE`, and manages `sysfs` `sleep_animation` and hardware `config_rgb` (`boot` / `charging`).
- **Zero external Python dependencies:** Uses only Python stdlib (`os`, `fcntl`, `glob`, `asyncio`, `json`), so it works reliably on Decky Loader v3.3.1+ frozen Python 3.14/3.15 without `termios` or `hidapi`.
- **Hardware modes:**
  - **Static**
  - **Breathing** (2 colors)
  - **Color Cycle**
  - **Rainbow** (Left / Right)
  - **Strobing**
  - **4 Independent Zones** (2 halves per thumbstick)
  - **Battery Mode** (reactive red → yellow → green + charging pulse)
  - **Off**
- **Sleep resilience:** Automatically re-disables Windows Dynamic Lighting (`0x0059:0x0001`), arms the kernel LED class for `asus_rog_ally` restore, and re-applies the active RGB profile with a widening resume backoff (`0.5 … 30 s`).
- **Bilingual UI (PL / EN):** Automatically follows Steam's UI language with an optional manual override.
- **KDE Plasma applet:** The same backend is available from Desktop Mode as a tray applet (`org.deck.allyrgb`), sharing `settings.json` with the Decky plugin.

## Quick install

```bash
curl -fsSL https://github.com/Dragonk/rog-xbox-ally-x-steamos/raw/main/decky-ally-rgb/install.sh | bash
```

Or download and inspect first:

```bash
curl -LO https://github.com/Dragonk/rog-xbox-ally-x-steamos/raw/main/decky-ally-rgb/install.sh
chmod +x install.sh
./install.sh
```

The installer finds the newest `rgb-v*` release `.zip` in [this repository's releases](https://github.com/Dragonk/rog-xbox-ally-x-steamos/releases), extracts it into `~/homebrew/plugins/`, sets the SELinux context (`chcon`) when applicable (e.g., Bazzite / Fedora), and restarts `plugin_loader.service`.

## KDE Plasma applet (Desktop Mode)

```bash
curl -fsSL https://github.com/Dragonk/rog-xbox-ally-x-steamos/raw/main/decky-ally-rgb/install-kde.sh | bash
```

The installer installs a udev rule (`/etc/udev/rules.d/99-rog-ally-rgb.rules`, needs `sudo`) so the desktop user may write to the ASUS hidraw nodes; the Decky plugin runs as root and does not need it.

It registers the applet in the **notification area / system tray**, next to **Ally DSP**, and removes the accidental panel widget from 0.1.11. If it is not visible, open the tray settings and enable **Ally RGB** under *Application Status*.

The applet installs:

- `~/.local/bin/ally-rgb` — CLI backend
- `~/.local/share/ally-rgb/py_modules/ally_rgb/` — shared Python package
- `~/.local/share/plasma/plasmoids/org.deck.allyrgb/` — Plasma 6 applet

Both the applet and Decky use `~/homebrew/settings/Decky Ally RGB/settings.json`. Changes made in Desktop Mode are picked up by the Decky service within ~2 s and vice versa.

CLI examples:

```bash
ally-rgb json
ally-rgb set mode color_cycle
ally-rgb set brightness 30
ally-rgb set color '#00AEFF'
ally-rgb zone 1 '#FF0000'
ally-rgb reinit
ally-rgb diagnose
```

`diagnose` prints settings, every ASUS hidraw device with its collections and report IDs/sizes, the LED sysfs state, the latest Decky plugin log and relevant kernel/`plugin_loader` journal lines. If lighting still fails, run it and send the output.

Protocol smoke tests (use them to tell which path your MCU accepts):

```bash
ally-rgb debug xpad-red      # 0x5A D1 08 0C static red (kernel set_leds)
ally-rgb debug aura-red      # 0x5D B3 static red
ally-rgb debug aura-cycle    # 0x5D B3 color cycle
ally-rgb debug off
```

## Compatibility

| OS | Status | Notes |
|---|---|---|
| **SteamOS** | Supported | Works out of the box with Decky Loader. |
| **Bazzite** | Supported | `install.sh` applies `chcon` SELinux context automatically if SELinux is active. |
| **CachyOS** | Supported (with HHD note) | If **Handheld Daemon (HHD)** is active, disable RGB management (set RGB to disabled/unmanaged) in HHD so it does not overwrite the plugin's LED settings. |

## Troubleshooting

- **Lights randomly turn off or flash blue:** the plugin does not write the LED class while HID is available. If you upgraded from 0.1.5 or older, reboot once — the kernel driver may still hold a stale static colour (`multi_intensity=255 255 255 255`, brightness 76). Also disable RGB/LED management in **HHD**, **InputPlumber**, or any other daemon that writes `/sys/class/leds/ally:rgb:joystick_rings`; only one owner is allowed.
- Inspect the current kernel state:

```bash
cat /sys/class/leds/ally:rgb:joystick_rings/{brightness,multi_intensity,sleep_animation}
journalctl -u plugin_loader -b --no-pager | grep -i 'ally\|rgb'
```

- The Ally MCU stores LED power-state bits and effect settings in its own flash. That is why settings configured under Windows survive an OS reinstall; it is not the BIOS ROM.

## Credits

- Plugin source: [`decky-plugin/`](decky-plugin/) in this repository.
- License: MIT (see repository root [`LICENSE`](../LICENSE))
