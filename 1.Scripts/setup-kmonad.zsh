#!/bin/zsh

# KMonad for the Satechi keyboards, each run as a systemd service rather than
# started from Hyprland:
#   - Slim X1 (Bluetooth): /dev/input/slimx1, kmonad-slimx1.service
#   - Satechi Compact (USB): /dev/input/satechi-compact, kmonad-satechi-compact.service
# Installs kmonad, loads uinput at boot, installs each keyboard's udev rule
# (which creates its stable /dev/input path), and enables its service, which
# starts and stops with that keyboard.
# Safe to re-run: anything already in place is skipped.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

DOTFILES_DIR="${0:A:h:h:h}"
PROFILE_DIR="${DOTFILES_DIR}/imacarch-pro"

KBD_DIR="${HOME}/.config/kmonad/config"

# One line per keyboard: label|udev rule|service|kbd config|device path|how it connects
KEYBOARDS=(
    "Slim X1|90-kmonad-slimx1.rules|kmonad-slimx1.service|slim-x1.kbd|/dev/input/slimx1|connects over Bluetooth"
    "Satechi Compact|90-kmonad-satechi-compact.rules|kmonad-satechi-compact.service|satechi-compact.kbd|/dev/input/satechi-compact|is plugged in over USB"
)

echo "######################################################################################"
echo -e "               ${YELLOW}!!  KMonad (Satechi keyboards) Setup !!${NC}                          "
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

for kb in "${KEYBOARDS[@]}"; do
    kbd="${KBD_DIR}/${${(s:|:)kb}[4]}"
    if [[ ! -f "$kbd" ]]; then
        echo -e "${RED}${kbd} not found. Run ./install imacarch-pro first so ~/.config/kmonad is linked.${NC}"
        exit 1
    fi
done

echo -e "\n${BLUE}==> uinput kernel module...${NC}"
if [[ -f /etc/modules-load.d/uinput.conf ]]; then
    echo -e "${GREEN}uinput already loads at boot${NC}"
else
    echo uinput | sudo tee /etc/modules-load.d/uinput.conf >/dev/null
    echo -e "${GREEN}uinput set to load at boot${NC}"
fi
sudo modprobe uinput

echo -e "\n${BLUE}==> udev rules...${NC}"
rules_changed=false
for kb in "${KEYBOARDS[@]}"; do
    rule=${${(s:|:)kb}[2]}
    install_file "${PROFILE_DIR}/udev/${rule}" "/etc/udev/rules.d/${rule}" && rules_changed=true
done
if $rules_changed; then
    sudo udevadm control --reload-rules
fi
# Re-apply rules to keyboards that are already connected
sudo udevadm trigger --subsystem-match=input --action=change
sudo udevadm settle

echo -e "\n${BLUE}==> systemd services...${NC}"
for kb in "${KEYBOARDS[@]}"; do
    service=${${(s:|:)kb}[3]}
    install_file "${PROFILE_DIR}/systemd/${service}" "/etc/systemd/system/${service}" || true
done
sudo systemctl daemon-reload

failed=false
for kb in "${KEYBOARDS[@]}"; do
    parts=("${(@s:|:)kb}")
    label=${parts[1]} service=${parts[3]} device=${parts[5]} connects=${parts[6]}
    sudo systemctl enable "$service"
    if [[ -e "$device" ]]; then
        sudo systemctl restart "$service"
        sleep 1
        if systemctl is-active --quiet "$service"; then
            echo -e "${GREEN}${service} is running${NC}"
        else
            echo -e "${RED}${service} failed to start. Check: journalctl -u ${service} -b${NC}"
            failed=true
        fi
    else
        echo -e "${YELLOW}${label} not connected. ${service} will start when it ${connects}.${NC}"
    fi
done
if $failed; then
    exit 1
fi

echo -e "\n${GREEN}KMonad setup done.${NC}"
