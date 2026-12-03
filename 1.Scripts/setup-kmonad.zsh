#!/bin/zsh

# KMonad for the Satechi Slim X1 Bluetooth keyboard, run as a systemd service
# rather than started from Hyprland.
# Installs kmonad, loads uinput at boot, installs the udev rule that creates
# /dev/input/slimx1, and enables kmonad-slimx1.service, which starts and
# stops with the keyboard.
# Safe to re-run: anything already in place is skipped.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

DOTFILES_DIR="${0:A:h:h:h}"
PROFILE_DIR="${DOTFILES_DIR}/imacarch-pro"

UDEV_RULE="90-kmonad-slimx1.rules"
SERVICE="kmonad-slimx1.service"
KBD_CONFIG="${HOME}/.config/kmonad/config/slim-x1.kbd"

echo "######################################################################################"
echo -e "               ${YELLOW}!!  KMonad (Slim X1) Setup !!${NC}                          "
echo "######################################################################################"

# Copy a file into /etc only if it is missing or different.
install_file() {
    local src=$1 dst=$2
    if sudo cmp -s "$src" "$dst" 2>/dev/null; then
        echo -e "${GREEN}${dst} already up to date${NC}"
        return 1
    fi
    sudo install -Dm644 "$src" "$dst"
    echo -e "${GREEN}Installed ${dst}${NC}"
}

echo -e "\n${BLUE}==> Packages...${NC}"
# jq is used by kmonad/launch-app.sh
for pkg in kmonad jq; do
    if pacman -Q "$pkg" &>/dev/null; then
        echo -e "${GREEN}${pkg} already installed${NC}"
    else
        sudo pacman -S --noconfirm --needed "$pkg"
    fi
done

if [[ ! -f "$KBD_CONFIG" ]]; then
    echo -e "${RED}${KBD_CONFIG} not found. Run ./install imacarch-pro first so ~/.config/kmonad is linked.${NC}"
    exit 1
fi

echo -e "\n${BLUE}==> uinput kernel module...${NC}"
if [[ -f /etc/modules-load.d/uinput.conf ]]; then
    echo -e "${GREEN}uinput already loads at boot${NC}"
else
    echo uinput | sudo tee /etc/modules-load.d/uinput.conf >/dev/null
    echo -e "${GREEN}uinput set to load at boot${NC}"
fi
sudo modprobe uinput

echo -e "\n${BLUE}==> udev rule...${NC}"
if install_file "${PROFILE_DIR}/udev/${UDEV_RULE}" "/etc/udev/rules.d/${UDEV_RULE}"; then
    sudo udevadm control --reload-rules
fi
# Re-apply rules to a keyboard that is already connected
sudo udevadm trigger --subsystem-match=input --action=change
sudo udevadm settle

echo -e "\n${BLUE}==> systemd service...${NC}"
install_file "${PROFILE_DIR}/systemd/${SERVICE}" "/etc/systemd/system/${SERVICE}" || true
sudo systemctl daemon-reload
sudo systemctl enable "$SERVICE"

if [[ -e /dev/input/slimx1 ]]; then
    sudo systemctl restart "$SERVICE"
    sleep 1
    if systemctl is-active --quiet "$SERVICE"; then
        echo -e "${GREEN}${SERVICE} is running${NC}"
    else
        echo -e "${RED}${SERVICE} failed to start. Check: journalctl -u ${SERVICE} -b${NC}"
        exit 1
    fi
else
    echo -e "${YELLOW}Slim X1 not connected. The service will start when it connects over Bluetooth.${NC}"
fi

echo -e "\n${GREEN}KMonad setup done.${NC}"
