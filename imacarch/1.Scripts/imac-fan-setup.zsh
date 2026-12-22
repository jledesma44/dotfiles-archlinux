#!/bin/zsh

# Temperature-based fan speed for the iMac (iMac16,2). imac-fan-curve raises
# the fan's minimum speed from the SMC default at 75 C to full speed at 90 C.
# Safe to re-run: anything already in place is skipped.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

DOTFILES_DIR="${0:A:h:h:h}"
PROFILE_DIR="${DOTFILES_DIR}/imacarch"

SERVICE="imac-fan-curve.service"

echo "######################################################################################"
echo -e "               ${YELLOW}!!  iMac Fan Curve Setup !!${NC}                         "
echo "######################################################################################"

if [[ "$(cat /sys/class/dmi/id/product_name 2>/dev/null)" != "iMac16,2" ]]; then
    echo -e "${RED}This is not the iMac (iMac16,2). Nothing was changed.${NC}"
    exit 1
fi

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

echo -e "\n${BLUE}==> Fan curve service...${NC}"
changed=false
install_file "${PROFILE_DIR}/bin/imac-fan-curve" /usr/local/bin/imac-fan-curve 755 && changed=true
install_file "${PROFILE_DIR}/systemd/${SERVICE}" "/etc/systemd/system/${SERVICE}" && changed=true

if [[ -f /etc/systemd/system/imac-fan-min.service ]]; then
    sudo systemctl disable --now imac-fan-min.service
    sudo rm -f /etc/systemd/system/imac-fan-min.service
    echo -e "${GREEN}Removed the old imac-fan-min.service${NC}"
fi

sudo systemctl daemon-reload
sudo systemctl enable "$SERVICE"
if $changed || ! systemctl is-active --quiet "$SERVICE"; then
    sudo systemctl restart "$SERVICE"
    sleep 1
fi

if systemctl is-active --quiet "$SERVICE"; then
    echo -e "${GREEN}${SERVICE} is running${NC}"
else
    echo -e "${RED}${SERVICE} failed to start. Check: journalctl -u ${SERVICE} -b${NC}"
    exit 1
fi

echo -e "\n${GREEN}iMac fan setup done.${NC}"
