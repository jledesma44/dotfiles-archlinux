#!/bin/zsh

# Syncthing on the iMac (iMac16,2): limits it to one CPU core and scans the
# Development folder at 3 AM instead of on an interval, to keep the iMac cool.
# Safe to re-run: anything already in place is skipped.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

DOTFILES_DIR="${0:A:h:h:h}"
PROFILE_DIR="${DOTFILES_DIR}/imacarch"

SERVICE="syncthing@$(id -un).service"
LIMIT_FILE="/etc/systemd/system/${SERVICE}.d/cpu-limit.conf"
SCAN_UNIT="syncthing-nightly-scan"
SCAN_SCRIPT="${HOME}/.local/bin/syncthing-scan"
USER_UNITS="${HOME}/.config/systemd/user"
CONFIG="${HOME}/.local/state/syncthing/config.xml"

echo "######################################################################################"
echo -e "               ${YELLOW}!!  iMac Syncthing Setup !!${NC}                         "
echo "######################################################################################"

if [[ "$(cat /sys/class/dmi/id/product_name 2>/dev/null)" != "iMac16,2" ]]; then
    echo -e "${RED}This is not the iMac (iMac16,2). Nothing was changed.${NC}"
    exit 1
fi

if ! command -v syncthing >/dev/null; then
    echo -e "${RED}Syncthing is not installed. Nothing was changed.${NC}"
    exit 1
fi

if [[ ! -x "$SCAN_SCRIPT" ]]; then
    echo -e "${RED}${SCAN_SCRIPT} is missing. Install dotfiles-base first.${NC}"
    exit 1
fi

echo -e "\n${BLUE}==> CPU limit...${NC}"
if cmp -s "${PROFILE_DIR}/systemd/syncthing-cpu-limit.conf" "$LIMIT_FILE"; then
    echo -e "${GREEN}${LIMIT_FILE} already up to date${NC}"
else
    sudo install -Dm644 "${PROFILE_DIR}/systemd/syncthing-cpu-limit.conf" "$LIMIT_FILE"
    sudo systemctl daemon-reload
    if systemctl is-active --quiet "$SERVICE"; then
        sudo systemctl restart "$SERVICE"
    fi
    echo -e "${GREEN}Installed ${LIMIT_FILE}${NC}"
fi

echo -e "\n${BLUE}==> Syncthing service...${NC}"
if systemctl is-enabled --quiet "$SERVICE" && systemctl is-active --quiet "$SERVICE"; then
    echo -e "${GREEN}${SERVICE} is already enabled and running${NC}"
else
    sudo systemctl enable --now "$SERVICE"
fi

echo -e "\n${BLUE}==> Nightly scan timer...${NC}"
changed=false
for unit in "${SCAN_UNIT}.service" "${SCAN_UNIT}.timer"; do
    if cmp -s "${PROFILE_DIR}/systemd/${unit}" "${USER_UNITS}/${unit}"; then
        echo -e "${GREEN}${unit} already up to date${NC}"
    else
        install -Dm644 "${PROFILE_DIR}/systemd/${unit}" "${USER_UNITS}/${unit}"
        echo -e "${GREEN}Installed ${unit}${NC}"
        changed=true
    fi
done
systemctl --user daemon-reload
systemctl --user enable --now "${SCAN_UNIT}.timer"
if $changed; then
    systemctl --user restart "${SCAN_UNIT}.timer"
fi

echo -e "\n${BLUE}==> Interval scan...${NC}"
FOLDER_ID="$(sed -n 's/^ExecStart=.*syncthing-scan //p' "${PROFILE_DIR}/systemd/${SCAN_UNIT}.service")"
rc=0
/usr/bin/python3 -I - "$CONFIG" "$FOLDER_ID" <<'PY' || rc=$?
import json, os, ssl, sys, time, urllib.error, urllib.request
import xml.etree.ElementTree as ET

config, folder = sys.argv[1:]
for _ in range(30):
    if os.path.exists(config):
        break
    time.sleep(1)
else:
    sys.exit(4)
gui = ET.parse(config).getroot().find('gui')
base = ('https' if gui.get('tls') == 'true' else 'http') + '://' + gui.findtext('address')
context = ssl._create_unverified_context()

def call(path, method='GET', data=None):
    headers = {'X-API-Key': gui.findtext('apikey'), 'Content-Type': 'application/json'}
    body = None if data is None else json.dumps(data).encode()
    request = urllib.request.Request(base + path, method=method, data=body, headers=headers)
    with urllib.request.urlopen(request, timeout=20, context=context) as response:
        raw = response.read()
    return json.loads(raw) if raw.strip() else None

for _ in range(30):
    try:
        call('/rest/system/ping')
        break
    except (OSError, ValueError):
        time.sleep(1)
else:
    sys.exit(4)
path = '/rest/config/folders/' + folder
try:
    interval = call(path)['rescanIntervalS']
except urllib.error.HTTPError as error:
    sys.exit(3 if error.code == 404 else 4)
if interval != 0:
    call(path, 'PATCH', {'rescanIntervalS': 0})
    if call(path)['rescanIntervalS'] != 0:
        sys.exit(4)
PY

case $rc in
    0) echo -e "${GREEN}Interval scan is off for folder ${FOLDER_ID}${NC}" ;;
    3) echo -e "${YELLOW}Folder ${FOLDER_ID} is not in Syncthing yet. Add it with that ID, then run this again.${NC}" ;;
    *)
        echo -e "${RED}Could not change the scan interval. Check: journalctl -u ${SERVICE} -b${NC}"
        exit 1
        ;;
esac

echo -e "\n${GREEN}iMac Syncthing setup done.${NC}"
