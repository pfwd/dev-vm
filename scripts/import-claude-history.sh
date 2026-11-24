#!/usr/bin/env bash
# Run from the Mac. Copies Claude Code history for a repo from the client's Mac account into its VM.
# Usage: ./scripts/import-claude-history.sh <client> <repo-name>
set -euo pipefail

client="${1:?usage: import-claude-history.sh <client> <repo-name>}"
repo="${2:?usage: import-claude-history.sh <client> <repo-name>}"
root="$(cd "$(dirname "$0")/.." && pwd)"
client_env="$HOME/.config/dev-vm/clients/$client/client.env"
user="${DEV_VM_USER:-peter}"
leases=/Library/Preferences/Parallels/parallels_dhcp_leases

die() { echo "Error: $*" >&2; exit 1; }
env_value() { sed -n "s/^$1=//p" "$client_env" | tail -1; }

[ -f "$client_env" ] || die "$client_env not found."
echo "$repo" | grep -Eq '^[A-Za-z0-9._-]+$' || die "Invalid repo name: $repo"
account="$(env_value GIT_KEY_ACCOUNT)"
vm="$(env_value VM_NAME)"
echo "$account" | grep -Eq '^[a-z0-9._-]+$' || die "$client_env needs a valid GIT_KEY_ACCOUNT."
[ "$(prlctl list "$vm" -o status --no-header | tr -d ' ')" = running ] || die "$vm is not running."

mac="$(prlctl list -i "$vm" | sed -n 's/.*net0.*mac=\([0-9A-Fa-f]*\).*/\1/p' | tr 'A-F' 'a-f')"
ip="$(awk -F'[=",]' -v mac="$mac" '$5 == mac { print $3, $1 }' "$leases" | sort -n | tail -1 | cut -d' ' -f2)"
[ -n "$ip" ] || die "Could not find the IP address of $vm."
ssh_opts=(-o "StrictHostKeyChecking=accept-new" -o "UserKnownHostsFile=$root/.cache/known_hosts-$vm" -o LogLevel=ERROR)

old_path="/Users/$account/code/$repo"
new_path="/home/$user/code/$repo"
folder="$(printf '%s' "$old_path" | sed 's/[^a-zA-Z0-9]/-/g')"

ssh "${ssh_opts[@]}" "$user@$ip" 'mkdir -p ~/.config/dev-vm; cat > ~/.config/dev-vm/import-claude-history.py' \
  < "$root/scripts/import-claude-history.py"

echo "Copying history from the $account account (sudo will ask for your Mac password)..."
sudo -v
sudo -u "$account" -H env COPYFILE_DISABLE=1 tar -C "/Users/$account/.claude/projects" -cf - "./$folder" |
  ssh "${ssh_opts[@]}" "$user@$ip" "python3 ~/.config/dev-vm/import-claude-history.py '$old_path' '$new_path'"
