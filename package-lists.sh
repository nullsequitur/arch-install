#!/usr/bin/env bash
# package-lists.sh
# Parser script
# Part of the arch-install project:  nullsequitur@github

# Help function
_pl_show_help() {
  echo "package-lists.sh"
  echo ""
  echo "A parser that manipulates the packages database packages.dat into arrays."
  echo ""
  echo "Part of the arch-install project: nullsequitur@github."
  echo ""
  echo "Usage: source package-lists.sh"
  echo ""
  echo "The user chooses the maximum level of the package arrays created (stackable):"
  echo ""
  echo "    Level 1 -> Bootstrap level"
  echo "    Level 2 -> Console (TTY)"
  echo "    Level 3 -> Wayland interface (GUI)"
  echo "    Level 4 -> Complete package list"
  echo ""
  echo "Admin tools can optionally be included on the arrays as well."
  echo ""
}

# Check for help flag
if [[ "$1" == "-h" || "$1" == "--help" ]]; then
  _pl_show_help
  unset -f _pl_show_help # Clean up
  return 0 2>/dev/null || exit 0
fi

_pl_generate_package_lists() {
  # Clean potential package lists from previous runs
  unset pkgs_off_inst pkgs_aur_inst pkgs_off_skip pkgs_aur_skip

  # Setup local scope
  local _pl_script_path _pl_script_dir _pl_dat_file _pl_line
  local _pl_name _pl_repo _pl_status _pl_prio_tag _pl_prio_num _pl_max_prio _pl_input _pl_include_lvl0

  if [ -n "$BASH_SOURCE" ]; then _pl_script_path="${BASH_SOURCE[0]}"; else _pl_script_path="$0"; fi
  _pl_script_dir="$(cd "$(dirname "$_pl_script_path")" && pwd)"
  _pl_dat_file="$_pl_script_dir/packages.dat"

  if [[ ! -f "$_pl_dat_file" ]]; then
    echo "Error: Could not find the package database $_pl_dat_file"
    return 1
  fi

  # Installation level
  if [[ -t 0 ]]; then
    echo "------------------------------------------------"
    echo "Select Installation Level:"
    echo "  [1] Bootstrap Level"
    echo "  [2] Console Level"
    echo "  [3] Wayland GUI"
    echo "  [4] Daily Driver"
    echo "------------------------------------------------"
    printf "Enter max priority level (1-4) [2]: "
    read -r _pl_input

    if [[ "$_pl_input" =~ ^[1-4]$ ]]; then _pl_max_prio="$_pl_input"; else _pl_max_prio=2; fi

    # Optional Level 0 Prompt
    printf "Include Admin/Recovery Tools? [y/N]: "
    read -r _pl_input

    if [[ "$_pl_input" =~ ^[Yy]$ ]]; then _pl_include_lvl0="Y"; else _pl_include_lvl0="N"; fi
  else
    # Defaults to Level 2 (Console level) without Admin Tools if not interactive
    _pl_max_prio=2
    _pl_include_lvl0="N"
  fi

  # Initialize arrays
  pkgs_off_inst=()
  pkgs_aur_inst=()
  pkgs_off_skip=()
  pkgs_aur_skip=()

  # Parsing

  # Loop through the data file
  while read -r _pl_line || [ -n "$_pl_line" ]; do
    _pl_line="${_pl_line%%#*}"           # strip comments
    _pl_line="${_pl_line//[[:space:]]/}" # clear whitespace
    [[ -z "$_pl_line" ]] && continue     # skip line if empty

    # Extract fields separated by colon
    IFS=':' read -r _pl_name _pl_repo _pl_status _pl_prio_tag <<<"$_pl_line"

    # Extract integer from the level tag
    _pl_prio_num="${_pl_prio_tag#lvl_}"

    # Priority filter
    if ! [[ "$_pl_prio_num" =~ ^[0-9]+$ ]]; then continue; fi

    if [[ "$_pl_prio_num" -eq 0 ]]; then
      if [[ "$_pl_include_lvl0" != "Y" ]]; then continue; fi
    elif [[ "$_pl_prio_num" -gt "$_pl_max_prio" ]]; then
      continue
    fi

    # Sort into arrays
    case "$_pl_repo:$_pl_status" in
    "official_repos:install_this") pkgs_off_inst+=("$_pl_name") ;;
    "aur_repository:install_this") pkgs_aur_inst+=("$_pl_name") ;;
    "official_repos:skip_install") pkgs_off_skip+=("$_pl_name") ;;
    "aur_repository:skip_install") pkgs_aur_skip+=("$_pl_name") ;;
    esac

  done <"$_pl_dat_file"

  # Make the arrays available to the current shell environment
  # Export here is used to mark them as intended global ourputs
  export pkgs_off_inst pkgs_aur_inst pkgs_off_skip pkgs_aur_skip
}

# Auto-execute list creation
_pl_generate_package_lists

# Cleanup
unset -f _pl_show_help
unset -f _pl_generate_package_lists
