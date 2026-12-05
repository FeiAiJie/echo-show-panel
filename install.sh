#!/usr/bin/env bash
# Installs echo-show-panel user files or optional system udev/systemd units.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage:
  ./install.sh                              Install panel, Hermes Weston profile, helper, and blank cursor for $USER
  sudo ./install.sh --system [USER]         Install USB RNDIS udev rule, systemd unit, and autoconfig script
  sudo ./install.sh --system [USER] --seatd-override
                                            Also install hermes-kms-seatd group socket drop-in for multi-tenant mode
EOF
}

install_user() {
  if [[ "${EUID}" -eq 0 ]]; then
    echo "Error: run user install as your desktop user (not root). Use --system for udev/systemd." >&2
    exit 1
  fi

  echo "==> Installing Echo Panel to ${HOME}/.config/echo-panel/"
  mkdir -p "${HOME}/.config/echo-panel"
  cp -a "${REPO_DIR}/panel/." "${HOME}/.config/echo-panel/"
  chmod 755 "${HOME}/.config/echo-panel/echo-panel.py"

  echo "==> Installing host launcher to ${HOME}/.local/bin/echo-launch-on-host"
  mkdir -p "${HOME}/.local/bin"
  install -m 755 "${REPO_DIR}/scripts/echo-launch-on-host" "${HOME}/.local/bin/echo-launch-on-host"

  echo "==> Generating transparent touch cursor theme (echo-blank)"
  python3 "${REPO_DIR}/scripts/make-blank-cursor.py" "${HOME}"

  echo "==> Installing Hermes isolated Weston kiosk profile"
  mkdir -p "${HOME}/.config/hermes/session-compositors"
  sed "s|__HOME__|${HOME}|g" \
    "${REPO_DIR}/hermes/session-compositors/weston.conf.in" \
    > "${HOME}/.config/hermes/session-compositors/weston.conf"
  cp "${REPO_DIR}/hermes/session-compositors/weston.ini.template" \
    "${HOME}/.config/hermes/session-compositors/weston.ini.template"

  if [[ ! -f "${HOME}/.config/hermes/hermes.conf" ]]; then
    cp "${REPO_DIR}/hermes/hermes.conf.example" "${HOME}/.config/hermes/hermes.conf"
    echo "    Created ~/.config/hermes/hermes.conf"
  else
    echo "    Preserved existing ~/.config/hermes/hermes.conf (compare with hermes/hermes.conf.example)"
  fi

  if [[ ! -f "${HOME}/.config/hermes/apps.json" ]]; then
    cp "${REPO_DIR}/hermes/apps.json.example" "${HOME}/.config/hermes/apps.json"
    echo "    Created ~/.config/hermes/apps.json with ECHOPNL entry"
  else
    echo "    Preserved existing ~/.config/hermes/apps.json (merge ECHOPNL from hermes/apps.json.example)"
  fi

  mkdir -p "${HOME}/Pictures/Wallpapers/EchoShow"

  echo ""
  echo "User installation complete."
  echo "Next steps:"
  echo "  1. Drop panel wallpapers into ~/Pictures/Wallpapers/EchoShow/ (optional)"
  echo "  2. Restart Hermes: systemctl --user restart hermes.service"
  echo "  3. Optional USB RNDIS auto-connect: sudo ./install.sh --system ${USER}"
}

install_system() {
  if [[ "${EUID}" -ne 0 ]]; then
    echo "Error: --system requires root privileges (use sudo)." >&2
    exit 1
  fi

  local target_user="${1:-${SUDO_USER:-}}"
  local install_seatd="${2:-0}"

  if [[ -z "${target_user}" || "${target_user}" == "root" ]]; then
    echo "Error: specify your desktop username: sudo ./install.sh --system <username>" >&2
    exit 1
  fi
  if ! id "${target_user}" >/dev/null 2>&1; then
    echo "Error: user '${target_user}' does not exist." >&2
    exit 1
  fi

  echo "==> Installing /usr/local/bin/echoshow-rndis-autoconf for user '${target_user}'"
  sed "s|__USER__|${target_user}|g" \
    "${REPO_DIR}/scripts/echoshow-rndis-autoconf.in" \
    > /usr/local/bin/echoshow-rndis-autoconf
  chmod 755 /usr/local/bin/echoshow-rndis-autoconf

  echo "==> Installing udev rule and systemd service"
  install -m 644 "${REPO_DIR}/system/99-echoshow-rndis.rules" \
    /etc/udev/rules.d/99-echoshow-rndis.rules
  install -m 644 "${REPO_DIR}/system/echoshow-rndis-autoconf.service" \
    /etc/systemd/system/echoshow-rndis-autoconf.service

  if [[ "${install_seatd}" -eq 1 ]]; then
    echo "==> Installing hermes-kms-seatd@.service drop-in"
    mkdir -p /etc/systemd/system/hermes-kms-seatd@.service.d
    install -m 644 "${REPO_DIR}/system/hermes-kms-seatd-override.conf" \
      /etc/systemd/system/hermes-kms-seatd@.service.d/override.conf
  fi

  systemctl daemon-reload
  udevadm control --reload-rules
  echo "System installation complete."
}

case "${1:-}" in
  "")
    install_user
    ;;
  -h|--help)
    usage
    ;;
  --system)
    shift
    target_user=""
    seatd_flag=0
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --seatd-override) seatd_flag=1 ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
        *) target_user="$1" ;;
      esac
      shift
    done
    install_system "${target_user}" "${seatd_flag}"
    ;;
  *)
    echo "Unknown option: $1" >&2
    usage
    exit 2
    ;;
esac
