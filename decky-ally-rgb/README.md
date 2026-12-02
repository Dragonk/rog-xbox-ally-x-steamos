# Decky Ally RGB — Hardware RGB Control for RC73XA

Dedicated **Decky Loader** plugin for full hardware RGB control on the **ASUS ROG Xbox Ally X (RC73XA)** (`0B05:1B4C`) and the **ROG Ally** family, hosted at [Dragonk/decky-ally-rgb](https://github.com/Dragonk/decky-ally-rgb).

## Features

- **Direct HID + sysfs control:** Communicates with the controller (`0B05:1B4C`) over HID usage page `0xFF31:0x0080` (found by parsing `/sys/class/hidraw/*/device/report_descriptor`) and manages `sysfs` `sleep_animation` and hardware `config_rgb` (`boot` / `charging`).
- **Zero external Python dependencies:** Uses only Python stdlib (`os`, `glob`, `asyncio`, `json`), so it works reliably on Decky Loader v3.3.1+ frozen Python 3.14/3.15 without `termios` or `hidapi`.
- **Hardware modes:**
  - **Static**
  - **Breathing** (2 colors)
  - **Color Cycle**
  - **Rainbow** (Left / Right)
  - **Strobing**
  - **4 Independent Zones** (2 halves per thumbstick)
  - **Battery Mode** (reactive red → yellow → green + charging pulse)
  - **Off**
- **Sleep resilience:** Automatically re-disables Windows Dynamic Lighting (`0x0059:0x0001`) and re-applies the active RGB profile after system suspend/resume.
- **Bilingual UI (PL / EN):** Automatically follows Steam's UI language with an optional manual override.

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

The installer fetches the latest release `.zip` from [Dragonk/decky-ally-rgb releases](https://github.com/Dragonk/decky-ally-rgb/releases/latest), extracts it into `~/homebrew/plugins/`, sets the SELinux context (`chcon`) when applicable (e.g., Bazzite / Fedora), and restarts `plugin_loader.service`.

## Compatibility

| OS | Status | Notes |
|---|---|---|
| **SteamOS** | Supported | Works out of the box with Decky Loader. |
| **Bazzite** | Supported | `install.sh` applies `chcon` SELinux context automatically if SELinux is active. |
| **CachyOS** | Supported (with HHD note) | If **Handheld Daemon (HHD)** is active, disable RGB management (set RGB to disabled/unmanaged) in HHD so it does not overwrite the plugin's LED settings. |

## Credits

- Upstream plugin repository: [Dragonk/decky-ally-rgb](https://github.com/Dragonk/decky-ally-rgb)
- License: MIT (see repository root [`LICENSE`](../LICENSE))
