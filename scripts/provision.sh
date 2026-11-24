#!/usr/bin/env bash
# Runs inside the VM (called by vm.sh). Sets the client's Git identity and clones its repositories.
# Safe to re-run: existing keys and clones are left alone.
set -euo pipefail

ssh_key="$HOME/.ssh/id_ed25519_git"

# Receives the existing key as a tar stream on stdin, so it never touches disk on the Mac.
if [ "${1:-}" = --import-key ]; then
  umask 077
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
  tmp="$(mktemp -d "$HOME/.ssh/.import.XXXXXX")"
  trap 'rm -rf "$tmp"' EXIT
  tar -xf - -C "$tmp"
  [ -s "$tmp/id_ed25519" ] && [ -s "$tmp/id_ed25519.pub" ] || { echo "Error: key import was incomplete." >&2; exit 1; }
  mv "$tmp/id_ed25519" "$ssh_key"
  mv "$tmp/id_ed25519.pub" "$ssh_key.pub"
  chmod 600 "$ssh_key"
  chmod 644 "$ssh_key.pub"
  exit 0
fi

env_file="${1:?usage: provision.sh <client.env>}"
git_name="" git_email="" git_repos=""
while IFS='=' read -r key value || [ -n "$key" ]; do
  case "$key" in
    GIT_NAME) git_name="$value" ;;
    GIT_EMAIL) git_email="$value" ;;
    GIT_REPOS) git_repos="$value" ;;
  esac
done < "$env_file"

[ -f "$ssh_key" ] && [ -f "$ssh_key.pub" ] || { echo "Error: $ssh_key is missing." >&2; exit 1; }

git_dir="$HOME/.config/git"
include="$git_dir/client.inc"
signers="$git_dir/allowed_signers"
mkdir -p "$git_dir" "$HOME/code"

echo "$git_email namespaces=\"git\" $(cat "$ssh_key.pub")" > "$signers"

rm -f "$include"
git config --file "$include" user.name "$git_name"
git config --file "$include" user.email "$git_email"
git config --file "$include" user.signingKey "$ssh_key.pub"
git config --file "$include" gpg.format ssh
git config --file "$include" gpg.ssh.allowedSignersFile "$signers"
git config --file "$include" commit.gpgSign true
git config --file "$include" core.sshCommand \
  "ssh -i $ssh_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"

for repo in $git_repos; do
  name="$(basename "$repo" .git)"
  if [ -e "$HOME/code/$name" ]; then
    echo "~/code/$name already exists, leaving it alone."
    continue
  fi
  git clone "$repo" "$HOME/code/$name" || echo "Warning: could not clone $repo." >&2
done
