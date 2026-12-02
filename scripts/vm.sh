#!/usr/bin/env bash
# Run from the Mac. Installs the client's VM if it doesn't exist, otherwise applies the current config.
# Usage: ./scripts/vm.sh <generic|client-name>
# Optional: DEV_VM_NAME, DEV_VM_CPUS, DEV_VM_MEMORY_MB, DEV_VM_DISK_MB (sizes apply to new VMs only;
# the same can be set per VM in client.env as VM_NAME, VM_CPUS, VM_MEMORY_MB, VM_DISK_MB).
# New VMs are encrypted with Parallels (prlctl encrypt); set DEV_VM_ENCRYPT=0 to skip.
set -euo pipefail

client="${1:?usage: vm.sh <generic|client-name>}"
root="$(cd "$(dirname "$0")/.." && pwd)"
private="$HOME/.config/dev-vm"
client_dir="$private/clients/$client"
client_env="$client_dir/client.env"
env_value() { if [ -f "$client_env" ]; then sed -n "s/^$1=//p" "$client_env" | tail -1; fi; }
vm="${DEV_VM_NAME:-$(env_value VM_NAME)}"
vm="${vm:-dev-$client}"
cpus="${DEV_VM_CPUS:-$(env_value VM_CPUS)}"
cpus="${cpus:-6}"
memory="${DEV_VM_MEMORY_MB:-$(env_value VM_MEMORY_MB)}"
memory="${memory:-24576}"
disk="${DEV_VM_DISK_MB:-$(env_value VM_DISK_MB)}"
disk="${disk:-131072}"
cache="$root/.cache"

die() { echo "Error: $*" >&2; exit 1; }
log() { echo "==> $*"; }

for tool in prlctl docker ssh tar shasum nc; do
  command -v "$tool" >/dev/null || die "$tool is not installed."
done
docker info >/dev/null 2>&1 || die "Docker is not running."
case "$client" in _*|installer) die "'$client' is not a client." ;; esac
[ "$client" = generic ] || [ -f "$client_dir/default.nix" ] || die "$client_dir/default.nix not found (copy clients/_template)."
mkdir -p "$cache"

# The build tree: the repo plus your private defaults and this one client's config
# under ./local. client.env stays out, as anything here ends up in the Nix store.
stage="$HOME/.cache/dev-vm/stage/$client"
rm -rf "$stage"
mkdir -p "$stage/local"
COPYFILE_DISABLE=1 tar -C "$root" --exclude=./.cache --exclude=./.git --exclude=./local --exclude=.DS_Store -cf - . | tar -xf - -C "$stage"
[ -f "$private/defaults.nix" ] && cp "$private/defaults.nix" "$stage/local/defaults.nix"
if [ "$client" != generic ]; then
  mkdir -p "$stage/local/clients/$client"
  cp "$client_dir"/*.nix "$stage/local/clients/$client/"
fi

if [ -f "$client_env" ]; then
  grep -q CHANGE_ME "$client_env" && die "Fill in the CHANGE_ME values in $client_env first."
  [ -n "$(env_value GIT_NAME)" ] && [ -n "$(env_value GIT_EMAIL)" ] || die "$client_env needs GIT_NAME and GIT_EMAIL."
  echo "$(env_value GIT_KEY_ACCOUNT)" | grep -Eq '^[a-z0-9._-]+$' || die "$client_env needs a valid GIT_KEY_ACCOUNT."
  for repo in $(env_value GIT_REPOS); do
    case "$repo" in
      git@*:*|ssh://*) ;;
      *) die "$repo is not an SSH URL (expected git@host:org/repo.git)." ;;
    esac
  done
  echo "$vm" | grep -Eq '^[A-Za-z0-9._-]+$' || die "Invalid VM_NAME: $vm"
  host="$(env_value VM_HOST)"
  [ -z "$host" ] || echo "$host" | grep -Eq '^[A-Za-z0-9.:-]+$' || die "Invalid VM_HOST: $host"
  for n in "$cpus" "$memory" "$disk"; do echo "$n" | grep -Eq '^[0-9]+$' || die "VM_CPUS, VM_MEMORY_MB and VM_DISK_MB must be numbers."; done
fi

in_nix() {
  docker run --rm --platform linux/arm64 -v dev-vm-nix:/nix -v "$stage":/src:ro -v "$cache":/out \
    -e NIX_CONFIG="$(printf 'experimental-features = nix-command flakes\nsandbox = false\nfilter-syscalls = false')" \
    nixos/nix:latest sh -c "mkdir -p /tmp/w && tar -C /src --exclude=./.cache --exclude=./.git -cf - . | tar -xf - -C /tmp/w && cd /tmp/w && $1"
}

# Changing or starting an encrypted VM needs its password on stdin; reading its state doesn't.
vm_password=""
is_encrypted() { prlctl list -i "$vm" 2>/dev/null | grep -q 'Encrypted: yes'; }
prl() {
  local out
  if is_encrypted; then
    if [ -z "$vm_password" ]; then
      read -rsp "Encryption password for $vm: " vm_password
      echo
    fi
    out="$(printf '%s\n' "$vm_password" | prlctl "$@" 2>&1)" || { echo "$out" >&2; return 1; }
  else
    out="$(prlctl "$@" 2>&1 </dev/null)" || { echo "$out" >&2; return 1; }
  fi
  if echo "$out" | grep -q 'Failed to authorise'; then
    die "Wrong encryption password for $vm."
  fi
}

encrypt_vm() {
  local password confirm
  echo "Choose an encryption password for $vm. Store it in your password manager: it can't be recovered."
  while :; do
    read -rsp "Password (12+ characters): " password; echo
    read -rsp "Confirm password: " confirm; echo
    [ "$password" = "$confirm" ] && [ "${#password}" -ge 12 ] && break
    echo "Passwords didn't match or were too short, try again."
  done
  log "Encrypting $vm..."
  printf '%s\n%s\n' "$password" "$password" | prlctl encrypt "$vm" >/dev/null 2>&1
  is_encrypted || die "Encrypting $vm failed."
  vm_password="$password"
}

marker() { prlctl list -i "$vm" | sed -n 's/^Description: //p'; }
set_marker() { prl set "$vm" --description "dev-vm:$1:$client"; }
status() { prlctl list "$vm" -o status --no-header | tr -d ' '; }

ensure_running() {
  case "$(status)" in
    running) ;;
    suspended|paused) prl resume "$vm" ;;
    *) prl start "$vm" ;;
  esac
}

# shellcheck source=scripts/vm-address.sh
. "$root/scripts/vm-address.sh"

ssh_opts() {
  if [ "$1" = root ]; then
    echo "-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
  else
    echo "-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$cache/known_hosts-$vm -o LogLevel=ERROR"
  fi
}

# Sets $ip once the VM accepts SSH for the given user.
wait_ssh() {
  local i
  log "Waiting for SSH as $1..."
  for i in $(seq 1 100); do
    # The installer ISO doesn't announce VM_HOST, so root uses the leased IP.
    if [ "$1" = root ]; then ip="$(lease_ip)"; else ip="$(vm_address)"; fi
    # shellcheck disable=SC2046
    if [ -n "$ip" ] && ssh $(ssh_opts "$1") -o BatchMode=yes -o ConnectTimeout=3 "$1@$ip" true 2>/dev/null; then
      [ "$1" = root ] || note_fallback "$ip"
      return
    fi
    sleep 3
  done
  die "$vm did not accept SSH as $1. Check its console in Parallels."
}

send_repo() { # user, remote directory
  # shellcheck disable=SC2046
  COPYFILE_DISABLE=1 tar -C "$stage" -czf - . |
    ssh $(ssh_opts "$1") "$1@$ip" "rm -rf '$2' && mkdir -p '$2' && tar -xzf - -C '$2'"
}

provision() {
  [ -f "$client_env" ] || return 0
  log "Configuring Git identity and repositories..."
  # shellcheck disable=SC2046
  ssh $(ssh_opts "$user") "$user@$ip" 'umask 077; mkdir -p ~/.config/dev-vm; cat > ~/.config/dev-vm/client.env' < "$client_env"
  # shellcheck disable=SC2046
  ssh $(ssh_opts "$user") "$user@$ip" 'cat > ~/.config/dev-vm/provision.sh' < "$root/scripts/provision.sh"
  # shellcheck disable=SC2046
  if ! ssh $(ssh_opts "$user") "$user@$ip" 'test -f ~/.ssh/id_ed25519_git'; then
    local account
    account="$(env_value GIT_KEY_ACCOUNT)"
    log "Copying the Git key from the $account account (sudo will ask for your Mac password)..."
    sudo -v
    # shellcheck disable=SC2046
    sudo -u "$account" -H env COPYFILE_DISABLE=1 tar -C "/Users/$account/.ssh" -cf - id_ed25519 id_ed25519.pub |
      ssh $(ssh_opts "$user") "$user@$ip" 'bash ~/.config/dev-vm/provision.sh --import-key'
  fi

  # shellcheck disable=SC2046
  ssh -t $(ssh_opts "$user") "$user@$ip" 'bash ~/.config/dev-vm/provision.sh ~/.config/dev-vm/client.env'
}

ensure_iso() {
  local hash
  hash="$(cat "$stage/flake.nix" "$stage/flake.lock" "$stage"/local/defaults.nix 2>/dev/null | shasum -a 256 | cut -c1-12)"
  iso="$cache/installer-$hash.iso"
  [ -f "$iso" ] && return
  log "Building the installer ISO (first run takes a few minutes)..."
  rm -f "$cache"/installer-*.iso
  in_nix "nix build --no-link --print-out-paths .#nixosConfigurations.installer.config.system.build.isoImage > /tmp/path && cp \$(cat /tmp/path)/iso/*.iso /out/installer-$hash.iso && chmod 644 /out/installer-$hash.iso"
}

install_vm() {
  ensure_iso
  if ! prlctl list -i "$vm" >/dev/null 2>&1; then
    log "Creating $vm ($cpus CPUs, $((memory / 1024)) GB RAM, $((disk / 1024)) GB disk)..."
    prlctl create "$vm" --distribution ubuntu >/dev/null
    set_marker installing
    prl set "$vm" --cpus "$cpus" --memsize "$memory"
    prl set "$vm" --device-set hdd0 --iface sata --size "$disk"
  fi
  if [ "$(status)" != running ]; then
    prl set "$vm" --device-set cdrom0 --image "$iso" --connect
    prl set "$vm" --device-bootorder "cdrom0 hdd0"
  fi
  # Encrypted before first boot, so nothing is ever written to the disk unencrypted.
  if [ "${DEV_VM_ENCRYPT:-1}" != 0 ] && ! is_encrypted; then
    encrypt_vm
  fi
  ensure_running
  wait_ssh root
  send_repo root /root/dev-vm

  log "Installing $client..."
  # shellcheck disable=SC2046
  ssh -t $(ssh_opts root) "root@$ip" "/root/dev-vm/scripts/install.sh '$client'"
  # shellcheck disable=SC2046
  ssh $(ssh_opts root) "root@$ip" "sync; umount -R /mnt; poweroff" || true

  local i
  for i in $(seq 1 40); do [ "$(status)" = stopped ] && break; sleep 3; done
  [ "$(status)" = stopped ] || die "$vm did not shut down after install."

  prl set "$vm" --device-set cdrom0 --disconnect
  prl set "$vm" --device-bootorder "hdd0 cdrom0"
  set_marker installed
  rm -f "$cache/known_hosts-$vm"
  prl start "$vm"
  wait_ssh "$user"
  provision
  log "$vm is ready at $user@$ip"
}

update_vm() {
  ensure_running
  wait_ssh "$user"
  local dir="/tmp/dev-vm-$$"
  send_repo "$user" "$dir"
  log "Applying $client to $vm (sudo will ask for your VM password)..."
  # shellcheck disable=SC2046
  ssh -t $(ssh_opts "$user") "$user@$ip" \
    "sudo nixos-rebuild switch --flake '$dir#$client'; rc=\$?; rm -rf '$dir'; exit \$rc"
  provision
  log "$vm is up to date."
}

user="$(in_nix "nix eval --raw .#nixosConfigurations.$client.config.devVm.user.name")"

if prlctl list -i "$vm" >/dev/null 2>&1; then
  current="$(marker)"
  case "$current" in
    "dev-vm:installed:$client") update_vm ;;
    "dev-vm:installing:$client") log "Resuming unfinished install of $vm."; install_vm ;;
    dev-vm:*) die "$vm belongs to a different client ($current)." ;;
    *) die "$vm already exists and was not created by this script. Refusing to touch it." ;;
  esac
else
  install_vm
fi
