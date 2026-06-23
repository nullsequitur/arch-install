#!/usr/bin/env bash
# verify-packages.sh
# Verifier script
# Part of the arch-install project:  nullsequitur@github

# Help Function
_vp_show_help() {
  echo "verify-packages.sh"
  echo ""
  echo "Verifies that the packages parsed by package-lists.sh (user selection of the packages.dat database)"
  echo "are actually available in the Official Repositories or AUR."
  echo ""
  echo "Part of the arch-install project: nullsequitur@github."
  echo ""
  echo "Usage: source verify-packages.sh"
  echo ""
}

if [[ "$1" == "-h" || "$1" == "--help" ]]; then
  _vp_show_help
  unset -f _vp_show_help
  return 0 2>/dev/null || exit 0
fi

# Main Verification Function
_vp_verify_system() {
  # Setup local scope
  # Paths
  local _vp_script_path _vp_script_dir _vp_lib_file
  if [ -n "$BASH_SOURCE" ]; then _vp_script_path="${BASH_SOURCE[0]}"; else _vp_script_path="$0"; fi
  _vp_script_dir="$(cd "$(dirname "$_vp_script_path")" && pwd)"
  _vp_lib_file="$_vp_script_dir/package-lists.sh"

  # Colors
  local BOLD="\e[1m" RESET="\e[0m" GREEN="\e[32m" RED="\e[31m" BLUE="\e[34m" YELLOW="\e[33m"

  # Call the parser
  if [[ -f "$_vp_lib_file" ]]; then
    source "$_vp_lib_file"
  else
    echo -e "${RED}Error: $_vp_lib_file not found.${RESET}"
    return 1
  fi

  # Verify scope selection
  local _vp_scope_repo="B"
  local _vp_scope_status="I"
  local _vp_input=""

  if [[ "$VERIFY_AUTO_MODE" == "true" ]]; then
    echo -e "${BLUE}Running in Auto-Verification Mode (Install List Only)...${RESET}"
  else
    echo ""
    echo -e "${BOLD}Package Verification Scope${RESET}"
    echo "-----------------------------------"

    echo "Repositories: [O]fficial, [A]UR, [B]oth (Default)"
    printf "Select: "
    read -r _vp_input
    _vp_scope_repo=$(echo "$_vp_input" | tr '[:lower:]' '[:upper:]')
    [[ -z "$_vp_scope_repo" ]] && _vp_scope_repo="B"

    echo "Status: [I]nstall (Default), [S]kipped, [A]ll"
    printf "Select: "
    read -r _vp_input
    _vp_scope_status=$(echo "$_vp_input" | tr '[:lower:]' '[:upper:]')
    [[ -z "$_vp_scope_status" ]] && _vp_scope_status="I"
  fi

  # Initialize check lists
  local -a check_off=()
  local -a check_aur=()

  if [[ "$_vp_scope_repo" =~ [OB] ]]; then
    if [[ "$_vp_scope_status" =~ [IA] ]]; then check_off+=("${pkgs_off_inst[@]}"); fi
    if [[ "$_vp_scope_status" =~ [SA] ]]; then check_off+=("${pkgs_off_skip[@]}"); fi
  fi

  if [[ "$_vp_scope_repo" =~ [AB] ]]; then
    if [[ "$_vp_scope_status" =~ [IA] ]]; then check_aur+=("${pkgs_aur_inst[@]}"); fi
    if [[ "$_vp_scope_status" =~ [SA] ]]; then check_aur+=("${pkgs_aur_skip[@]}"); fi
  fi

  # Package counts
  local count_off=${#check_off[@]}
  local count_aur=${#check_aur[@]}
  local total_count=$((count_off + count_aur))

  echo -e "\n${BOLD}Verifying $total_count Packages ($count_off Official / $count_aur AUR)...${RESET}"

  # Initialize missing and misplaced lists
  local missing_off=0
  local missing_aur=0
  local misplaced_aur=0
  local pkg pkg_info ret actual_repo

  # Verify Official Packages
  if [[ $count_off -gt 0 ]]; then
    for pkg in "${check_off[@]}"; do
      if ! pacman -Si "$pkg" &>/dev/null; then
        echo -e "  ${RED}[MISSING]${RESET} $pkg (Official)"
        ((missing_off++))
      fi
    done
  fi

  # Verify AUR Packages
  if [[ $count_aur -gt 0 ]]; then
    if command -v yay &>/dev/null; then
      for pkg in "${check_aur[@]}"; do
        # Force Locale C to ensure 'Repository' keyword is English
        pkg_info=$(LC_ALL=C yay -Si "$pkg" 2>/dev/null)
        ret=$?

        if [[ $ret -ne 0 ]]; then
          echo -e "  ${RED}[MISSING]${RESET} $pkg (AUR)"
          ((missing_aur++))
        else
          # Check Repository field
          if echo "$pkg_info" | command grep -qi "^Repository[[:space:]]*:[[:space:]]*aur"; then
            : # Success
          else
            actual_repo=$(echo "$pkg_info" | command grep -i "^Repository" | awk -F: '{print $2}' | xargs)
            echo -e "  ${RED}[MISPLACED]${RESET} $pkg (Tag: AUR -> Found: $actual_repo)"
            ((misplaced_aur++))
          fi
        fi
      done
    else
      echo -e "  ${YELLOW}[INFO]${RESET} 'yay' not installed. AUR check skipped."
    fi
  fi

  # Summary Report
  echo ""
  echo "-----------------------------------"
  local failed=0

  # Official Report
  if [[ $count_off -eq 0 ]]; then
    echo -e "Official repositories:  ${YELLOW}N/A (None selected)${RESET}"
  elif [[ $missing_off -eq 0 ]]; then
    echo -e "Official repositories:  ${GREEN}SUCCESS${RESET}"
  else
    echo -e "Official repositories:  ${RED}$missing_off package(s) missing${RESET}"
    failed=1
  fi

  # AUR Report
  if [[ $count_aur -eq 0 ]]; then
    echo -e "AUR:                    ${YELLOW}N/A (None selected)${RESET}"
  elif command -v yay &>/dev/null; then
    local total_aur_issues=$((missing_aur + misplaced_aur))
    if [[ $total_aur_issues -eq 0 ]]; then
      echo -e "AUR:                    ${GREEN}SUCCESS${RESET}"
    else
      local msg_parts=()
      [[ $missing_aur -gt 0 ]] && msg_parts+=("$missing_aur missing")
      [[ $misplaced_aur -gt 0 ]] && msg_parts+=("$misplaced_aur misplaced")

      local IFS=","
      local err_str="${msg_parts[*]}"
      unset IFS # Paranoid Fix: Reset IFS to system default

      echo -e "AUR:                    ${RED}$err_str${RESET}"
      failed=1
    fi
  else
    echo -e "AUR:                    ${YELLOW}Skipped (No Helper)${RESET}"
  fi

  echo "-----------------------------------"

  if [[ $failed -eq 0 ]]; then return 0; else return 1; fi
}

# Execute
_vp_verify_system
_vp_ret=$?

# Cleanup
unset -f _vp_show_help
unset -f _vp_verify_system

# Safe Exit (Return if sourced, Exit if executed)
if [[ "${BASH_SOURCE[0]}" != "${0}" ]]; then
  return "$_vp_ret"
else
  exit "$_vp_ret"
fi
