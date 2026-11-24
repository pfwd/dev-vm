#!/usr/bin/env bash
# Run from the Mac. Moves a repo, its Docker volumes and images from a client's Mac account into its VM.
# The Mac copy is left intact: its containers are stopped during the copy and restarted afterwards.
# Usage: ./scripts/migrate-account.sh <client> <repo-name> [--home-only]
#   --home-only copies just MIGRATE_HOME_DIRS, without touching containers.
# Re-runnable: volumes and images already in the VM are skipped, and the repo is only copied once.
set -euo pipefail

client="${1:?usage: migrate-account.sh <client> <repo-name>}"
repo="${2:?usage: migrate-account.sh <client> <repo-name> [--home-only]}"
home_only=false
[ "${3:-}" = --home-only ] && home_only=true
root="$(cd "$(dirname "$0")/.." && pwd)"
client_env="$HOME/.config/dev-vm/clients/$client/client.env"
user="${DEV_VM_USER:-peter}"
leases=/Library/Preferences/Parallels/parallels_dhcp_leases

die() { echo "Error: $*" >&2; exit 1; }
log() { echo "==> $*"; }
env_value() { sed -n "s/^$1=//p" "$client_env" | tail -1; }

[ -f "$client_env" ] || die "$client_env not found."
echo "$repo" | grep -Eq '^[A-Za-z0-9._-]+$' || die "Invalid repo name: $repo"
account="$(env_value GIT_KEY_ACCOUNT)"
vm="$(env_value VM_NAME)"
home_dirs="$(env_value MIGRATE_HOME_DIRS)"
echo "$account" | grep -Eq '^[a-z0-9._-]+$' || die "$client_env needs a valid GIT_KEY_ACCOUNT."
[ "$(prlctl list "$vm" -o status --no-header | tr -d ' ')" = running ] || die "$vm is not running."

mac="$(prlctl list -i "$vm" | sed -n 's/.*net0.*mac=\([0-9A-Fa-f]*\).*/\1/p' | tr 'A-F' 'a-f')"
ip="$(awk -F'[=",]' -v mac="$mac" '$5 == mac { print $3, $1 }' "$leases" | sort -n | tail -1 | cut -d' ' -f2)"
[ -n "$ip" ] || die "Could not find the IP address of $vm."
ssh_opts=(-o "StrictHostKeyChecking=accept-new" -o "UserKnownHostsFile=$root/.cache/known_hosts-$vm" -o LogLevel=ERROR)

src="/Users/$account/code/$repo"
dst="/home/$user/code/$repo"
marker=".config/dev-vm/migrated-$repo"

as_account() { sudo -u "$account" -H env COPYFILE_DISABLE=1 DOCKER_HOST="unix:///Users/$account/.docker/run/docker.sock" "$@"; }
mac_docker() { as_account docker "$@"; }
# in_vm never reads the terminal; vm_pipe is for commands fed through a pipe.
in_vm() { ssh -n "${ssh_opts[@]}" "$user@$ip" "$@"; }
vm_pipe() { ssh "${ssh_opts[@]}" "$user@$ip" "$@"; }

log "Checking access (sudo will ask for your Mac password)..."
sudo -v
[ "$home_only" = true ] || mac_docker info >/dev/null 2>&1 || die "Docker Desktop is not running in the $account account."
in_vm 'docker info >/dev/null' || die "Docker is not reachable in $vm."
as_account test -d "$src" || die "$src not found."

copy_home_paths() {
  for dir in $home_dirs; do
    echo "$dir" | grep -Eq '^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$' && ! echo "$dir" | grep -q '\.\.' || die "Invalid MIGRATE_HOME_DIRS entry: $dir"
    if in_vm "test -e ~/$dir"; then
      log "~/$dir already exists in $vm, skipping."
    else
      log "Copying ~/$dir..."
      as_account tar -C "/Users/$account" -cf - "$dir" | vm_pipe 'tar -xf - -C ~'
    fi
  done
}

if [ "$home_only" = true ]; then
  copy_home_paths
  log "Done."
  exit 0
fi

# Images used by the stacks, minus Docker Desktop's own Kubernetes images.
images="$(mac_docker image ls --format '{{.Repository}}:{{.Tag}}' |
  grep -vE '^(<none>|kindest/|docker/desktop-|envoyproxy/|registry\.k8s\.io/)' | grep -v ':<none>$' || true)"
missing_images=""
for image in $images; do
  in_vm "docker image inspect '$image' >/dev/null 2>&1" || missing_images="$missing_images $image"
done

repo_kb=0
in_vm "test -f ~/$marker" || repo_kb="$(as_account du -sk "$src" | cut -f1)"
image_kb=0
for image in $missing_images; do
  image_kb=$((image_kb + $(mac_docker image inspect -f '{{.Size}}' "$image") / 1024))
done
free_kb="$(in_vm "df -Pk ~ | tail -1" | awk '{print $4}')"
need_kb=$((repo_kb + image_kb + 10 * 1024 * 1024))
echo "Repo to copy: $((repo_kb / 1024 / 1024)) GB, images to copy: $((image_kb / 1024 / 1024)) GB (upper bound), VM free: $((free_kb / 1024 / 1024)) GB"
[ "$free_kb" -gt "$need_kb" ] || die "Not enough space in $vm (needs about $((need_kb / 1024 / 1024)) GB)."
read -rp "Stop the $account containers and copy everything into $vm? [y/N] " answer
[ "$answer" = y ] || { echo "Aborted."; exit 1; }

if [ -n "$missing_images" ]; then
  log "Copying $(echo $missing_images | wc -w | tr -d ' ') images (containers keep running)..."
  # shellcheck disable=SC2086
  mac_docker save $missing_images | vm_pipe 'docker load'
fi

running="$(mac_docker ps -q)"
restart_mac() {
  if [ -n "$running" ]; then
    log "Restarting the containers in the $account account..."
    # shellcheck disable=SC2086
    mac_docker start $running >/dev/null || echo "Warning: some containers did not restart." >&2
  fi
}
trap restart_mac EXIT

# Recorded so the stacks can be brought up the same way in the VM.
manifest="$(for c in $running; do
  mac_docker inspect -f '{{.Name}}	{{index .Config.Labels "com.docker.compose.project"}}	{{index .Config.Labels "com.docker.compose.service"}}	{{index .Config.Labels "com.docker.compose.project.working_dir"}}	{{index .Config.Labels "com.docker.compose.project.config_files"}}	{{.Config.Image}}' "$c"
done | sed "s#$src#$dst#g")"

if [ -n "$running" ]; then
  log "Stopping $(echo $running | wc -w | tr -d ' ') containers in the $account account..."
  # shellcheck disable=SC2086
  mac_docker stop $running >/dev/null
fi

if in_vm "test -f ~/$marker"; then
  log "Repo already migrated, skipping (remove ~/$marker in the VM to copy it again)."
else
  log "Copying $src ($((repo_kb / 1024 / 1024)) GB)..."
  in_vm "rm -rf '$dst.incoming' && mkdir -p '$dst.incoming'"
  as_account tar -C "$src" -cf - . | vm_pipe "tar -xf - -C '$dst.incoming'"

  log "Repointing Git worktrees to $dst and moving the old clone aside..."
  vm_pipe bash -s -- "$src" "$dst" <<'REMOTE'
set -euo pipefail
src="$1" dst="$2" staging="$2.incoming"
cd "$staging"
fixed=0
while IFS= read -r -d '' file; do
  if grep -qF "$src" "$file"; then
    sed -i "s#$src#$dst#g" "$file"
    fixed=$((fixed + 1))
  fi
done < <(find . -maxdepth 5 -path ./.git -prune -o -name .git -type f -print0; find .git -type f -path '*/worktrees/*/gitdir' -print0)
echo "Repointed $fixed worktree files."
if [ -e "$dst" ]; then
  mv "$dst" "$dst.clone-$(date +%Y%m%d-%H%M%S)"
fi
mv "$staging" "$dst"
REMOTE
  in_vm "mkdir -p ~/.config/dev-vm && touch ~/$marker"
fi


log "Copying named volumes..."
in_vm 'docker image inspect debian:bookworm-slim >/dev/null 2>&1 || docker pull -q debian:bookworm-slim >/dev/null'
for volume in $(mac_docker volume ls -q | grep -vE '^[0-9a-f]{64}$'); do
  if in_vm "docker volume inspect '$volume' >/dev/null 2>&1"; then
    echo "  $volume: already in $vm, skipped"
    continue
  fi
  project="$(mac_docker volume inspect -f '{{index .Labels "com.docker.compose.project"}}' "$volume")"
  name="$(mac_docker volume inspect -f '{{index .Labels "com.docker.compose.volume"}}' "$volume")"
  labels=""
  [ -n "$project" ] && labels="--label com.docker.compose.project=$project --label com.docker.compose.volume=$name"
  in_vm "docker volume create $labels '$volume' >/dev/null"
  mac_docker run --rm -v "$volume:/from:ro" alpine tar -C /from -cf - . |
    vm_pipe "docker run --rm -i -v '$volume:/to' debian:bookworm-slim tar -C /to -xpf - --numeric-owner --same-owner"
  echo "  $volume: copied"
done

log "Creating shared networks..."
for network in $(mac_docker network ls --format '{{.Name}}' | grep -vE '_default$|^(bridge|host|none|kind)$'); do
  in_vm "docker network inspect '$network' >/dev/null 2>&1 || docker network create '$network' >/dev/null"
  echo "  $network"
done

copy_home_paths

printf '%s\n' "$manifest" | vm_pipe "cat > ~/.config/dev-vm/stacks-$repo.tsv"

log "Comparing Git state (uncommitted changes per working copy)..."
for dir in . $(as_account sh -c "cd '$src' && ls -d apps/*/* 2>/dev/null"); do
  [ "$dir" = . ] || as_account test -e "$src/$dir/.git" || continue
  before="$(as_account git -C "$src/$dir" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
  after="$(in_vm "git -C '$dst/$dir' status --porcelain 2>/dev/null | wc -l" | tr -d ' ')"
  flag=""; [ "$before" = "$after" ] || flag="  <-- differs"
  printf '  %-50s mac=%-4s vm=%s%s\n' "$dir" "$before" "$after" "$flag"
done

log "Done. Stack details saved in $vm at ~/.config/dev-vm/stacks-$repo.tsv"
