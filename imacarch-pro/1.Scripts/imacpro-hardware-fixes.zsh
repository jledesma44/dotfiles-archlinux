#!/bin/zsh

# Wi-Fi firmware, speaker/mic profile, mic boost and speaker bass filter for the
# 2017 iMac Pro (iMacPro1,1) on Omarchy with the linux-t2 kernel.
# Safe to re-run: anything already in place is skipped.

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m'

DOTFILES_DIR="${0:A:h:h:h}"
PROFILE_DIR="${DOTFILES_DIR}/imacarch-pro"

FW_PKG_URL="https://github.com/NoaHimesaka1873/arch-mact2-mirror/releases/download/release/apple-bcm-firmware-14.0-1-any.pkg.tar.zst"
FW_PKG_SHA256="f2cd47d9e3fb9658f16997b2d9ace3033b57925b8c6ddd86ccc3d07d0c3e9559"
FW_SRC="usr/lib/firmware/brcm/brcmfmac4364b2-pcie.apple,ekans"
FW_DST="/usr/lib/firmware/brcm/brcmfmac4364b2-pcie"
typeset -A FW_FILES=(
    bin        ".bin:837b83cea19be2ff13061f93c1f2b64907b90cc520a393888385def11473ba37"
    clm_blob   ".clm_blob:d3b6021d5953686eb93e359c65e2290a4471f2ef8b0419aa1243e9ef43e4f1fc"
    txcap_blob ".txcap_blob:eea63cdc9163889941a8b15bc7af62d7c4b2d8b0507eb425865aa567536aeda8"
    txt        "-HRPN-m-7.7.txt:c0d835fdc2ca34ebccf1d59d599b375eba03d329fe03ae159722f7e6e73692c9"
)

UCM_DIR="/usr/share/alsa/ucm2"
UCM_FILES=(
    "AppleT2/HiFi-iMacPro.conf"
    "conf.d/AppleT2x4/Apple T2 Audio.conf"
)

PIPEWIRE_DIR="${HOME}/.config/pipewire/pipewire.conf.d"
PIPEWIRE_FILES=(
    "50-imacpro-mic.conf"
    "51-imacpro-speakers.conf"
)

audio_changed=0

echo "######################################################################################"
echo -e "               ${YELLOW}!!  iMac Pro Hardware Fixes !!${NC}                         "
echo "######################################################################################"

if [[ "$(cat /sys/class/dmi/id/product_name 2>/dev/null)" != "iMacPro1,1" ]]; then
    echo -e "${RED}This is not an iMac Pro (iMacPro1,1). Nothing was changed.${NC}"
    exit 1
fi

if [[ "$(uname -r)" != *t2* ]]; then
    echo -e "${YELLOW}Warning: not running a T2 kernel ($(uname -r)). Audio needs linux-t2.${NC}"
fi

echo -e "\n${BLUE}==> Limiter plugin for the speaker filter...${NC}"
if pacman -Q lsp-plugins-lv2 &>/dev/null; then
    echo -e "${GREEN}lsp-plugins-lv2 already installed${NC}"
else
    sudo pacman -S --noconfirm --needed lsp-plugins-lv2
fi

echo -e "\n${BLUE}==> Wi-Fi firmware (BCM4364, board ekans, module HRPN-m-7.7)...${NC}"
fw_ok=1
for key in ${(k)FW_FILES}; do
    want="${FW_FILES[$key]#*:}"
    if [[ ! -f "${FW_DST}.${key}" ]] || [[ "$(sha256sum "${FW_DST}.${key}" | cut -d' ' -f1)" != "$want" ]]; then
        fw_ok=0
    fi
done

if (( fw_ok )); then
    echo -e "${GREEN}Wi-Fi firmware already installed${NC}"
else
    workdir="$(mktemp -d)"
    trap 'rm -rf "$workdir"' EXIT
    echo "Downloading firmware package..."
    curl -fL# --retry 3 -o "${workdir}/fw.pkg.tar.zst" "$FW_PKG_URL"
    if [[ "$(sha256sum "${workdir}/fw.pkg.tar.zst" | cut -d' ' -f1)" != "$FW_PKG_SHA256" ]]; then
        echo -e "${RED}Firmware package checksum mismatch. Nothing was installed.${NC}"
        exit 1
    fi
    mkdir -p "${workdir}/x"
    for key in ${(k)FW_FILES}; do
        bsdtar -xf "${workdir}/fw.pkg.tar.zst" -C "${workdir}/x" "${FW_SRC}${FW_FILES[$key]%%:*}"
    done
    for key in ${(k)FW_FILES}; do
        src="${workdir}/x/${FW_SRC}${FW_FILES[$key]%%:*}"
        if [[ "$(sha256sum "$src" | cut -d' ' -f1)" != "${FW_FILES[$key]#*:}" ]]; then
            echo -e "${RED}Checksum mismatch for ${src:t}. Nothing was installed.${NC}"
            exit 1
        fi
    done
    for key in ${(k)FW_FILES}; do
        sudo install -m644 "${workdir}/x/${FW_SRC}${FW_FILES[$key]%%:*}" "${FW_DST}.${key}"
    done
    echo "Reloading the Wi-Fi driver..."
    sudo modprobe -r brcmfmac_wcc 2>/dev/null || true
    sudo modprobe -r brcmfmac || true
    sudo modprobe brcmfmac
    echo -e "${GREEN}Wi-Fi firmware installed${NC}"
fi

echo -e "\n${BLUE}==> Speaker and microphone profile (ALSA UCM)...${NC}"
for f in "${UCM_FILES[@]}"; do
    if cmp -s "${PROFILE_DIR}/alsa-ucm2/${f}" "${UCM_DIR}/${f}"; then
        echo -e "${GREEN}${f:t} already installed${NC}"
    else
        sudo install -Dm644 "${PROFILE_DIR}/alsa-ucm2/${f}" "${UCM_DIR}/${f}"
        echo -e "${GREEN}${f:t} installed${NC}"
        audio_changed=1
    fi
done

echo -e "\n${BLUE}==> Microphone boost and speaker bass filter (PipeWire)...${NC}"
mkdir -p "$PIPEWIRE_DIR"
for f in "${PIPEWIRE_FILES[@]}"; do
    src="${PROFILE_DIR}/pipewire/pipewire.conf.d/${f}"
    dst="${PIPEWIRE_DIR}/${f}"
    if [[ -L "$dst" && "$(readlink -f "$dst")" == "${src:A}" ]]; then
        echo -e "${GREEN}${f} already linked${NC}"
        continue
    fi
    if [[ -e "$dst" || -L "$dst" ]]; then
        if ! cmp -s "$src" "$dst"; then
            mv "$dst" "${dst}.bak.$(date +%s)"
            echo -e "${YELLOW}Existing ${f} differed; backed it up${NC}"
        else
            rm "$dst"
        fi
    fi
    ln -s "$src" "$dst"
    echo -e "${GREEN}${f} linked${NC}"
    audio_changed=1
done

if (( audio_changed )); then
    echo -e "\n${BLUE}==> Restarting audio...${NC}"
    systemctl --user restart pipewire wireplumber pipewire-pulse
fi

for i in {1..10}; do
    pactl list short sinks 2>/dev/null | grep -q imacpro_speakers && break
    sleep 1
done
if pactl list short sinks 2>/dev/null | grep -q imacpro_speakers; then
    pactl set-sink-volume imacpro_speakers 100%
    echo -e "${GREEN}iMac Pro Speakers filter set to 100% (use the volume keys as normal)${NC}"
else
    echo -e "${YELLOW}iMac Pro Speakers output not found yet; after a reboot run: pactl set-sink-volume imacpro_speakers 100%${NC}"
fi

echo -e "\n${GREEN}Done.${NC} If the Wi-Fi firmware or audio profile was newly installed, a reboot is recommended."
