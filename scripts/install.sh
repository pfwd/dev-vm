#!/usr/bin/env bash
# Run as root from the NixOS minimal ISO, inside a clone of this repo.
# Usage: sudo ./scripts/install.sh <generic|client-name>
set -euo pipefail

target="${1:?usage: install.sh <generic|client-name>}"

if [ "$(uname -s)" != "Linux" ] || ! command -v nixos-install >/dev/null || ! command -v nix >/dev/null; then
  echo "Error: run this inside the Parallels VM, booted from the NixOS minimal ISO." >&2
  echo "It erases the VM's disk, so it will not run on macOS or an existing Linux install." >&2
  exit 1
fi
[ "$(id -u)" -eq 0 ] || { echo "Error: run with sudo." >&2; exit 1; }

flake="$(cd "$(dirname "$0")/.." && pwd)"
nix=(nix --extra-experimental-features "nix-command flakes")

disk="$("${nix[@]}" eval --raw "$flake#nixosConfigurations.$target.config.disko.devices.disk.main.device")"
user="$("${nix[@]}" eval --raw "$flake#nixosConfigurations.$target.config.devVm.user.name")"

if lsblk -nro MOUNTPOINT "$disk" | grep -qx "/"; then
  echo "Error: $disk holds the running system. Boot from the NixOS ISO first." >&2
  exit 1
fi

lsblk "$disk"
read -rp "This ERASES $disk and installs '$target'. Type the target name to continue: " confirm
[ "$confirm" = "$target" ] || { echo "Aborted."; exit 1; }

script="$("${nix[@]}" build --no-link --print-out-paths \
  "$flake#nixosConfigurations.$target.config.system.build.diskoScript")"
"$script"

nixos-install --no-root-passwd --flake "$flake#$target"

echo "Set the password for $user:"
nixos-enter --root /mnt -c "passwd $user"

echo "Install complete."
