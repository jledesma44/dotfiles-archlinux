#!/bin/zsh

# KMonad for the Satechi Slim X1 keyboard on the iMac (iMac16,2), run as
# systemd services rather than started from Hyprland. The same keyboard is
# used two ways, each with its own udev rule, device path and service:
#   - Bluetooth: /dev/input/slimx1,     kmonad-slim-x1.service
#   - USB cable: /dev/input/slimx1-usb, kmonad-slim-x1-usb.service
#     (over USB it shows up as "SONiX Satechi Compact Keyboard", 0c45:7016)
# Both run the same ~/.config/kmonad/config/slim-x1.kbd.
#
# slimx1-connect.service keeps trying to connect the keyboard over Bluetooth
# from boot until it connects (e.g. once the USB cable is unplugged after
# login), then exits.
#
# Installs kmonad, loads uinput at boot, installs the udev rules, services and
# the connect script, and enables everything. Each kmonad service starts and
# stops with its keyboard.
# Safe to re-run: anything already in place is skipped.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

DOTFILES_DIR="${0:A:h:h:h}"
PROFILE_DIR="${DOTFILES_DIR}/imacarch"

KBD="${HOME}/.config/kmonad/config/slim-x1.kbd"

# One line per connection: label|udev rule|service|device path|how it connects
KEYBOARDS=(
    "Slim X1 (Bluetooth)|90-kmonad-slim-x1.rules|kmonad-slim-x1.service|/dev/input/slimx1|connects over Bluetooth"
    "Slim X1 (USB)|91-kmonad-slim-x1-usb.rules|kmonad-slim-x1-usb.service|/dev/input/slimx1-usb|is plugged in over USB"
)

CONNECT_SCRIPT="slimx1-connect.sh"
CONNECT_SERVICE="slimx1-connect.service"

echo "######################################################################################"
echo -e "               ${YELLOW}!!  KMonad (Slim X1 keyboard) Setup !!${NC}                          "
echo "######################################################################################"

# Copy a file into place only if it is missing or different.
install_file() {
    local src=$1 dst=$2 mode=${3:-644}
    if sudo cmp -s "$src" "$dst" 2>/dev/null; then
        echo -e "${GREEN}${dst} already up to date${NC}"
        return 1
    fi
    sudo install -Dm"$mode" "$src" "$dst"
    echo -e "${GREEN}Installed ${dst}${NC}"
}

if [[ "$(cat /sys/class/dmi/id/product_name 2>/dev/null)" != iMac16,* ]]; then
    echo -e "${YELLOW}Warning: this is not the iMac (iMac16,x). These files were made for it.${NC}"
fi

echo -e "\n${BLUE}==> Packages...${NC}"
# jq is used by kmonad/launch-app.sh
for pkg in kmonad jq; do
    if pacman -Q "$pkg" &>/dev/null; then
        echo -e "${GREEN}${pkg} already installed${NC}"
    else
        sudo pacman -S --noconfirm --needed "$pkg"
    fi
done

if [[ ! -f "$KBD" ]]; then
    echo -e "${RED}${KBD} not found. Run ./install imacarch first so ~/.config/kmonad is linked.${NC}"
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
typeset -A changed
for kb in "${KEYBOARDS[@]}"; do
    service=${${(s:|:)kb}[3]}
    if install_file "${PROFILE_DIR}/systemd/${service}" "/etc/systemd/system/${service}"; then
        changed[$service]=1
    fi
done
sudo systemctl daemon-reload

failed=false
for kb in "${KEYBOARDS[@]}"; do
    parts=("${(@s:|:)kb}")
    label=${parts[1]} service=${parts[3]} device=${parts[4]} connects=${parts[5]}
    sudo systemctl enable "$service"
    if [[ -e "$device" ]]; then
        if $rules_changed || (( ${+changed[$service]} )) || ! systemctl is-active --quiet "$service"; then
            sudo systemctl restart "$service"
            sleep 1
        fi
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

echo -e "\n${BLUE}==> Bluetooth auto-connect...${NC}"
install_file "${PROFILE_DIR}/bin/${CONNECT_SCRIPT}" "/usr/local/bin/${CONNECT_SCRIPT}" 755 || true
install_file "${PROFILE_DIR}/systemd/${CONNECT_SERVICE}" "/etc/systemd/system/${CONNECT_SERVICE}" || true
sudo systemctl daemon-reload
sudo systemctl enable "$CONNECT_SERVICE"
echo -e "${GREEN}${CONNECT_SERVICE} enabled (runs at boot until the keyboard connects)${NC}"

if $failed; then
    exit 1
fi

echo -e "\n${GREEN}KMonad setup done.${NC}"
