# ASUS ROG Xbox Ally X (RC73XA) on SteamOS — plugin tracker

This repository is the **index** for the plugins and hardware modules I maintain for the
ASUS ROG Xbox Ally X. Each plugin lives in its own repository, has its own releases and
updates independently. This repository only tracks what exists, what it does, and where to
get it.

Real-device tested on RC73XA, SteamOS 3.9.5 (build 20261023.100), kernel 7.2.7-valve2,
Plasma 6.7.3, PipeWire 1.6.8, WirePlumber 0.5.18.

## Plugins and modules

| Plugin | Repository | What it does | Status |
|---|---|---|---|
| **Ally Audio** | [`Dragonk/decky-ally-audio`](https://github.com/Dragonk/decky-ally-audio) | Official ASUS/Dolby tuning on native PipeWire, WebRTC microphone enhancement, Decky panel and Plasma applet — no EasyEffects. | **recommended audio** |
| **Decky Ally RGB** | [`Dragonk/decky-ally-rgb`](https://github.com/Dragonk/decky-ally-rgb) | Hardware RGB for the RC73XA and ROG Ally: HID FEATURE reports + `sysfs`, boot/sleep recovery, PL/EN Decky panel, KDE applet and `ally-rgb` CLI. | stable |
| **Ally Fingerprint** | [`Dragonk/decky-fingerprint-unlock`](https://github.com/Dragonk/decky-fingerprint-unlock) | FocalTech FT9769 power-button fingerprint reader: Gaming Mode unlock, diagnostics, PL/EN UI, setup script and update-surviving guard. | stable |
| **Decky OptiScaler** | [`Dragonk/decky-optiscaler`](https://github.com/Dragonk/decky-optiscaler) | Frame generation and upscaling per game from Game Mode: OptiScaler v10, FSR 4.1.2 / FSR 4 Lite, live controls, wiki-driven setup, launcher-aware game discovery. Universal — works beyond the Ally. | stable |
| **Paddle M1/M2** | [`Dragonk/paddle-m1m2`](https://github.com/Dragonk/paddle-m1m2) | Rear-button (M1/M2) InputPlumber sysext guard that keeps the paddles working across SteamOS updates. | stable |
| **TDP Control** | [`Dragonk/plasma-tdp-control`](https://github.com/Dragonk/plasma-tdp-control) | KDE Plasma tray applet and `tdpctl` CLI for the performance profile, TDP limit, GPU clock and charge limit. Uses `steamos-manager` (the Steam QAM mechanism) with an `asus-armoury` fallback when `TdpLimit1` is not exported. | stable |
| **ROG Ally Audio** | [`Dragonk/decky-rog-ally-audio`](https://github.com/Dragonk/decky-rog-ally-audio) | The old EasyEffects-based audio plugin. Kept for existing users; new setups should use Ally Audio. | legacy |

Each row links to the repository's own README, releases and install instructions.

## Recommended setup

All Decky plugins are clean-install friendly: install the release ZIP from Decky and the
panel configures the rest. **Ally Audio** installs the PipeWire stack, **Ally Fingerprint**
installs fprintd, enrolls a finger and adds PAM/guard, and **Decky Ally RGB** installs the
udev rule and CLI. KDE applets are installed only when Plasma is detected; GNOME/headless
systems get only the CLI/udev parts.

1. **Audio** — install [Ally Audio](https://github.com/Dragonk/decky-ally-audio) from Decky
   and use **Setup → Install audio stack**. It replaces the EasyEffects stack with a native
   PipeWire chain; `install.sh` remains for CLI-only setups.
2. **RGB** — install [Decky Ally RGB](https://github.com/Dragonk/decky-ally-rgb) from its
   latest release. The plugin installs the udev rule and CLI, and the KDE applet only when
   Plasma is present.
3. **Fingerprint** — install
   [Ally Fingerprint](https://github.com/Dragonk/decky-fingerprint-unlock) from Decky and use
   **Set up fingerprint**: it installs fprintd, enrolls a finger, adds PAM and installs the
   guard. The setup script remains for manual use.
4. **Frame generation** — install
   [Decky OptiScaler](https://github.com/Dragonk/decky-optiscaler) and pick a game in the
   panel. It is not device-specific.
5. **Paddles** — install the guard from
   [paddle-m1m2](https://github.com/Dragonk/paddle-m1m2) on a device that already has the
   InputPlumber sysext.

Never run two audio DSPs at once: if the legacy EasyEffects plugin is installed, disable it
before using Ally Audio.

## Naming convention

- Device-specific plugins use **`Ally <function>`** (or a name that already contains
  `Ally`, such as `Decky Ally RGB` and `ROG Ally Audio`).
- Universal plugins keep their own product name and do **not** pretend to be device-specific
  — `Decky OptiScaler` is the example.
- The Decky menu name is a single string from `plugin.json`; Decky Loader does not localize
  plugin names in the menu. The plugins localize their own title and panel content (PL/EN).

## Hardware notes

- SteamOS replaces `/usr` on major updates. The fingerprint and paddle modules ship systemd
  guards that repair their stack after an update; the audio stack is reinstalled with its
  installer.
- The RC73XA has two fingerprint variants: FocalTech FT9769 (`2808:a78a`, supported) and
  Egis (`1c7a:0588`, different hardware).
- RGB and audio both touch hardware owned by other daemons. Do not let HHD, InputPlumber or
  another RGB daemon manage the same LEDs.
- The Dolby tuning is never redistributed here; it is downloaded from ASUS and verified by
  hash.

## License and credits

The tracker text is MIT (see [`LICENSE`](LICENSE)). Each plugin repository carries its own
license and credits. The audio work builds on Valve's PipeWire patterns, `bassobr/Ally DSP`
and `ernsto-12/decky-ally-dsp`; the RGB and fingerprint modules build on the work of their
respective upstream projects, listed in their repositories.
