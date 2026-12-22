#!/bin/zsh

# Internal speakers for the iMac (iMac16,2, Cirrus Logic CS4208) on Omarchy.
# The speakers stay silent in the plain Stereo profile and bypass the codec's
# hardware volume, so WirePlumber is set to use the Analog Surround 4.0 profile
# with software volume, and the internal display's HDMI audio is disabled so it
# stops taking the default output.
# Safe to re-run: anything already in place is skipped.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

DOTFILES_DIR="${0:A:h:h:h}"
PROFILE_DIR="${DOTFILES_DIR}/imacarch"

WIREPLUMBER_DIR="${HOME}/.config/wireplumber/wireplumber.conf.d"
WIREPLUMBER_FILES=(
    "imac-cs4208-speakers.conf"
)

echo "######################################################################################"
echo -e "               ${YELLOW}!!  iMac Audio Fix !!${NC}                         "
echo "######################################################################################"

if [[ "$(cat /sys/class/dmi/id/product_name 2>/dev/null)" != "iMac16,2" ]]; then
    echo -e "${RED}This is not the iMac (iMac16,2). Nothing was changed.${NC}"
    exit 1
fi

echo -e "\n${BLUE}==> WirePlumber speaker profile...${NC}"
changed=false
mkdir -p "$WIREPLUMBER_DIR"
for f in "${WIREPLUMBER_FILES[@]}"; do
    src="${PROFILE_DIR}/wireplumber/wireplumber.conf.d/${f}"
    dst="${WIREPLUMBER_DIR}/${f}"
    if cmp -s "$src" "$dst"; then
        echo -e "${GREEN}${dst} already up to date${NC}"
    else
        install -Dm644 "$src" "$dst"
        echo -e "${GREEN}Installed ${dst}${NC}"
        changed=true
    fi
done

if $changed; then
    echo -e "\n${BLUE}==> Restarting WirePlumber...${NC}"
    if systemctl --user restart wireplumber; then
        sleep 2
        echo -e "${GREEN}WirePlumber restarted${NC}"
    else
        echo -e "${YELLOW}Could not restart WirePlumber. The change applies at next login.${NC}"
    fi
fi

if wpctl status 2>/dev/null | grep -q 'Analog Surround 4.0'; then
    echo -e "${GREEN}Speakers are on the Analog Surround 4.0 profile${NC}"
else
    echo -e "${YELLOW}Speaker output not found yet. Check: wpctl status${NC}"
fi

echo -e "\n${GREEN}iMac audio fix done.${NC}"
