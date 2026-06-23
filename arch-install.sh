#!/usr/bin/env bash

# arch-install.sh

# Anti-source guard
if [[ "${BASH_SOURCE[0]}" != "${0}" ]]; then
  echo -e "\n\e[31m[ERROR] Do NOT source this script!\e[0m"
  echo "Run it as an executable: ./arch-install.sh"
  return 1
fi

# Setup and logging
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Log to /tmp for auto-cleanup on reboot
LOG_FILE="/tmp/arch-install-$(date +%Y%m%d-%H%M).log"

BOLD="\e[1m"
RESET="\e[0m"
CYAN="\e[36m"
RED="\e[31m"
YELLOW="\e[33m"
GREEN="\e[32m"

# Redirect all output to log and stdout
exec > >(tee -i "$LOG_FILE") 2>&1

echo -e "${BOLD}Starting Arch Linux Post-Installation${RESET}"
echo "Log file: $LOG_FILE"
echo "--------------------------------------------------"

# Safety checks
if [[ $EUID -eq 0 ]]; then
  echo -e "${RED}[ERROR] Do NOT run as root. Run as a normal user with sudo.${RESET}"
  exit 1
fi

if ! ping -c 1 archlinux.org >/dev/null 2>&1; then
  echo -e "${RED}[ERROR] No internet connection.${RESET}"
  exit 1
fi

echo -e "\n${CYAN}[+] Requesting Sudo Privileges...${RESET}"
if ! sudo -v; then
  echo -e "${RED}[ERROR] Sudo failed.${RESET}"
  exit 1
fi

# Keep sudo alive while this script runs
PARENT_PID=$$
(
  while kill -0 "$PARENT_PID" 2>/dev/null; do
    sudo -n true
    sleep 50
  done
) &
SUDO_LOOP_PID=$!
trap 'kill "$SUDO_LOOP_PID" 2>/dev/null' EXIT

# Check if pacman is locked
LOCK_FILE="/var/lib/pacman/db.lck"
if [[ -f "$LOCK_FILE" ]]; then
  echo -e "\n${RED}[!] Pacman Lock File Detected ($LOCK_FILE)${RESET}"
  printf "Delete lock file and continue? [y/N]: "
  read -r rm_lock </dev/tty
  if [[ "$rm_lock" =~ ^[Yy]$ ]]; then
    sudo rm -f "$LOCK_FILE"
  else
    echo "Aborting."
    exit 1
  fi
fi

# Data loading and verification
echo -e "\n${CYAN}[+] Package Selection & Verification${RESET}"

printf "Run verification check? [Y/n]: "
read -r do_verify </dev/tty

if [[ ! "$do_verify" =~ ^[Nn]$ ]]; then
  # Source the verifier
  if [[ -f "$SCRIPT_DIR/verify-packages.sh" ]]; then
    source "$SCRIPT_DIR/verify-packages.sh"
    if [[ $? -ne 0 ]]; then
      echo -e "${RED}[ABORT] Verification failed.${RESET}"
      exit 1
    fi
  else
    echo -e "${YELLOW}[WARNING] Verifier verify-packages.sh not found. Falling back to parser.${RESET}"
    source "$SCRIPT_DIR/package-lists.sh"
  fi
else
  # Source the parser directly
  if [[ -f "$SCRIPT_DIR/package-lists.sh" ]]; then
    source "$SCRIPT_DIR/package-lists.sh"
  else
    echo -e "${RED}[ERROR] Library package-lists.sh not found.${RESET}"
    exit 1
  fi
fi

# System prep
echo ""
printf "Optimize Mirrors using Reflector? [y/N]: "
read -r do_reflector </dev/tty
if [[ "$do_reflector" =~ ^[Yy]$ ]]; then
  echo -e "\n${CYAN}[+] Optimizing Mirrors...${RESET}"
  # Install reflector if missing
  if ! command -v reflector &>/dev/null; then
    echo -e "${YELLOW}Reflector not found. Installing...${RESET}"
    sudo pacman -S --noconfirm reflector
  fi
  sudo reflector --verbose --protocol https --latest 10 --score 5 --sort rate --download-timeout 20 --save /etc/pacman.d/mirrorlist
fi

# Compilation optimization
echo ""
printf "Optimize compilation (safe parallel mode)? [y/N]: "
read -r do_compile </dev/tty
if [[ "$do_compile" =~ ^[Yy]$ ]]; then
  echo -e "${CYAN}[+] Configuring makepkg (parallel compilation)...${RESET}"

  MAKEPKG_CONF_FILE="/etc/makepkg.conf"

  if [[ -f "$MAKEPKG_CONF_FILE" ]]; then
    # COMPRESSXZ: Force use of all threads
    sudo sed -i "s/^COMPRESSXZ=.*/COMPRESSXZ=(xz -c -z - --threads=0)/" "$MAKEPKG_CONF_FILE"

    # We keep 2 cores free to prevent RAM exhaustion
    total_cores=$(nproc)
    if [[ "$total_cores" -gt 2 ]]; then
      safe_cores=$((total_cores - 2))
    else
      safe_cores=1
    fi

    # Apply safe limit to MAKEFLAGS
    sudo sed -i "s/^#\?MAKEFLAGS=.*/MAKEFLAGS=\"-j${safe_cores}\"/" "$MAKEPKG_CONF_FILE"

    echo -e "${GREEN}    -> Cores set to ${safe_cores}. Compression threads enabled.${RESET}"
  else
    echo -e "${YELLOW}[WARNING] $MAKEPKG_CONF_FILE not found. Skipping optimization.${RESET}"
  fi
fi

echo -e "${CYAN}[+] Configuring Pacman...${RESET}"
sudo sed -i 's/^#ParallelDownloads/ParallelDownloads/' /etc/pacman.conf
sudo sed -i 's/^#Color/Color/' /etc/pacman.conf

echo -e "${CYAN}[+] Updating the system...${RESET}"
sudo pacman -Syu --noconfirm

# AUR management
if ! command -v yay &>/dev/null; then
  echo -e "\n${CYAN}[+] Bootstrapping 'yay'...${RESET}"
  # Ensure base-devel is there for compilation
  sudo pacman -S --needed --noconfirm base-devel git

  TEMP_DIR=$(mktemp -d)
  git clone https://aur.archlinux.org/yay.git "$TEMP_DIR/yay"
  pushd "$TEMP_DIR/yay" >/dev/null || exit
  makepkg -si --noconfirm
  popd >/dev/null || exit
  rm -rf "$TEMP_DIR"
fi

echo -e "\n${CYAN}[+] Full System Update (Yay)...${RESET}"
yay -Syu --noconfirm

# Installation
if [[ ${#pkgs_off_inst[@]} -gt 0 ]]; then
  echo -e "\n${CYAN}[+] Installing Official Packages...${RESET}"
  sudo pacman -S --needed --noconfirm "${pkgs_off_inst[@]}"
fi

if [[ ${#pkgs_aur_inst[@]} -gt 0 ]]; then
  echo -e "\n${CYAN}[+] Installing AUR Packages...${RESET}"
  yay -S --needed --noconfirm "${pkgs_aur_inst[@]}"
fi

# Cleanup
echo -e "\n${CYAN}[+] Cleaning Up...${RESET}"
# Remove orphans
if [[ -n $(pacman -Qtdq) ]]; then
  sudo pacman -Rns --noconfirm $(pacman -Qtdq)
fi
# Clean paccache (keep only 1 version)
if command -v paccache &>/dev/null; then
  sudo paccache -rk1
fi

echo -e "\n${CYAN}[+] Finalizing...${RESET}"
echo -e "${GREEN}${BOLD}Installation Complete!${RESET}"
