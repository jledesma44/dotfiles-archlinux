#!/bin/zsh

set -euo pipefail

YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m'

REPO="https://github.com/jledesma44/omarchy-mighty-mouse.git"
ID="jledesma44.mighty-mouse"
PLUGIN_DIR="$HOME/.config/omarchy/plugins/$ID"

echo "######################################################################################"
echo -e "               ${YELLOW}!!  Mighty Mouse !!${NC}                         "
echo "######################################################################################"

if [[ -d $PLUGIN_DIR/.git ]]; then
    omarchy plugin update "$ID" --yes
else
    omarchy plugin add "$REPO" --enable --yes
fi

"$PLUGIN_DIR/bin/setup" --yes --no-browser-flags

echo -e "${GREEN}Mighty Mouse is installed.${NC}"
