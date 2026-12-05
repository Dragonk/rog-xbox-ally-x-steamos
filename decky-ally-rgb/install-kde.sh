#!/usr/bin/env bash
# Install the Ally RGB CLI + KDE Plasma applet (Desktop Mode).
# Works from a local checkout or via:
#   curl -fsSL https://raw.githubusercontent.com/Dragonk/rog-xbox-ally-x-steamos/main/decky-ally-rgb/install-kde.sh | bash
set -euo pipefail

REPO="Dragonk/rog-xbox-ally-x-steamos"
TMP_DIR=""
trap '[[ -n "${TMP_DIR}" ]] && rm -rf "${TMP_DIR}"' EXIT

SELF="$(cd "$(dirname "$0")" 2>/dev/null && pwd || true)"
if [[ -n "${SELF}" && -d "${SELF}/decky-plugin/py_modules/ally_rgb" ]]; then
    SRC="${SELF}"
else
    command -v curl >/dev/null 2>&1 || { echo "Error: curl is required." >&2; exit 1; }
    command -v tar >/dev/null 2>&1 || { echo "Error: tar is required." >&2; exit 1; }
    TMP_DIR="$(mktemp -d)"
    RELEASES_JSON="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases?per_page=100" || true)"
    TAG="$(printf '%s\n' "${RELEASES_JSON}" \
        | grep -oE '"tag_name":[[:space:]]*"rgb-v[^"]+"' \
        | cut -d'"' -f4 | sort -uV | tail -n1 || true)"
    ARCHIVE_URL="https://github.com/${REPO}/archive/refs/heads/main.tar.gz"
    if [[ -n "${TAG}" ]]; then
        ARCHIVE_URL="https://github.com/${REPO}/archive/refs/tags/${TAG}.tar.gz"
    fi
    echo "Downloading ${ARCHIVE_URL}..."
    curl -fsSL "${ARCHIVE_URL}" | tar -xz -C "${TMP_DIR}"
    SRC="${TMP_DIR}/rog-xbox-ally-x-steamos-${TAG#rgb-v}/decky-ally-rgb"
    if [[ ! -d "${SRC}" ]]; then
        SRC="$(find "${TMP_DIR}" -maxdepth 2 -type d -name decky-ally-rgb | head -n1)"
    fi
    if [[ -z "${SRC}" || ! -d "${SRC}/decky-plugin/py_modules/ally_rgb" ]]; then
        echo "Error: could not locate decky-ally-rgb in the downloaded archive." >&2
        exit 1
    fi
fi

HOME_DIR="${HOME}"
if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
    HOME_DIR="$(getent passwd "${SUDO_USER}" | cut -d: -f6)"
fi

echo "1/4 Installing Python backend to ${HOME_DIR}/.local/share/ally-rgb"
install -d "${HOME_DIR}/.local/share/ally-rgb/py_modules" "${HOME_DIR}/.local/bin"
rm -rf "${HOME_DIR}/.local/share/ally-rgb/py_modules/ally_rgb"
cp -a "${SRC}/decky-plugin/py_modules/ally_rgb" "${HOME_DIR}/.local/share/ally-rgb/py_modules/"
install -m 755 "${SRC}/bin/ally-rgb" "${HOME_DIR}/.local/bin/ally-rgb"

echo "2/4 Installing Plasma applet"
install -d "${HOME_DIR}/.local/share/plasma/plasmoids"
rm -rf "${HOME_DIR}/.local/share/plasma/plasmoids/org.deck.allyrgb"
cp -a "${SRC}/plasma/org.deck.allyrgb" "${HOME_DIR}/.local/share/plasma/plasmoids/"

echo "3/4 Restarting Plasma shell"
if [[ "${HOME_DIR}" == "${HOME}" ]] && command -v systemctl >/dev/null 2>&1; then
    systemctl --user restart plasma-plasmashell.service || true
elif [[ -n "${SUDO_USER:-}" ]] && command -v sudo >/dev/null 2>&1; then
    sudo -u "${SUDO_USER}" systemctl --user restart plasma-plasmashell.service || true
fi

add_to_panel() {
    local qdbus=""
    for candidate in qdbus6 qdbus; do
        if command -v "${candidate}" >/dev/null 2>&1; then
            qdbus="${candidate}"
            break
        fi
    done
    if [[ -z "${qdbus}" || "${HOME_DIR}" != "${HOME}" ]]; then
        return 1
    fi
    local script='
        var panel = panels()[0];
        if (!panel) { print("no-panel"); }
        else {
            var ws = panel.widgets();
            var found = false;
            for (var i = 0; i < ws.length; i++) {
                if (ws[i].type === "org.deck.allyrgb") { found = true; break; }
            }
            if (found) { print("already-present"); }
            else { panel.addWidget("org.deck.allyrgb"); print("added"); }
        }
    '
    for _ in $(seq 1 20); do
        if timeout 3 "${qdbus}" org.kde.plasmashell /PlasmaShell \
            org.kde.PlasmaShell.evaluateScript "${script}" >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.5
    done
    return 1
}

echo "4/4 Adding Ally RGB to the panel"
if add_to_panel; then
    echo "  Widget added to the first panel."
else
    echo "  Could not add automatically. Use: right-click panel -> Add Widgets -> Ally RGB."
fi

echo
echo "Done. CLI: ally-rgb json | ally-rgb set mode color_cycle | ally-rgb set brightness 30"
echo "Troubleshooting: ally-rgb diagnose"
