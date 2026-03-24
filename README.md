# Arch Linux Post-Installation Ecosystem

This repository hosts a modular, semi-automated post-installation environment for Arch Linux. It
streamlines the setup of a custom Wayland desktop tailored to the author's personal needs, replacing
an older i3wm codebase, and is scripted entirely in native Bash to minimize dependencies. The
scripts handle everything immediately following a basic Arch Linux installation and the creation of
a sudo user.


## Installer Architecture

- **Installer (`arch-install.sh`):** The main script that calls the other scripts. After `pacman`
setup/optimisation, package installation, and system service configuration, the user is prompted to
setup the dotfiles.
- **Package database (`packages.dat`):** Every single package that we need to explicitly install.
Packages are defined with a colon-separated syntax, using tags that define the repository,
installation status (`STATUS_TAG`), and installation priority (`PRIORITY_TAG`) alongside a brief
package description.
- **Parser (`package-lists.sh`):** Bash-native, robust parsing library. Creates dynamic lists based
on user preferences.
- **Verifier (`verify-packages.sh`):** Bash-native, optional script that checks if every package
exists in the corresponding repository. Outputs diagnostic messages pointing to mismatched
repositories, not found packages etc. Useful to keep track of packages migrated from AUR, out of
date packages, and cross-checking when adding new packages. It utilizes the Parser script to
generate the lists that are to be verified.
- **System service (`enable-services.sh`):** Enables basic system services and handles root-level
configurations that exist outside of the user's home directory.
- **Dotfiles Setup (`dots-setup.sh`):** Clones the `dotfiles` repository from GitHub and then
symlinks every configuration file in the correct place (at `~` or `~/.config`).

## Deployment Strategy

Installations are scaled using priority tags (`lvl_n`) defined in the database.
- **lvl_0 (admin tools):** Optional. Tools for rescuing/installing systems. Useful for a portable
installation.
- **lvl_1 (bootstrap):** Kernel, Network, Sudo, vi, git... Should be installed already during basic
installation, but added here for completeness. This is a functional system with editor, sudo access,
internet access etc.
- **lvl_2 (console):** Fully functional TTY only system. No GUI.
- **lvl_3 (GUI-light):** Lightweight, fast, minimalist graphical environment. Purposefully avoiding
packages that require additional heavy dependencies.
- **lvl_4 (GUI-extra):** Backup and/or heavier applications. Levels 3 and 4 depend on the specific
use-case, but level 4 may for example include Firefox, LaTeX, Spotify, etc.

## Usage

1. Clone the repository: `git clone https://github.com/nullsequitur/arch-install.git ~/arch-install`
2. Navigate into the directory: `cd ~/arch-install`
3. Execute the main installer: `bash arch-install.sh`
