# Sourced by the scripts that reach a VM over SSH from the Mac.
# Expects $vm (the Parallels VM name) and env_value (reads a key from client.env).

leases=/Library/Preferences/Parallels/parallels_dhcp_leases

# The VM's IP from Parallels' Shared Network DHCP leases, matched by its MAC address.
lease_ip() {
  local mac
  mac="$(prlctl list -i "$vm" | sed -n 's/.*net0.*mac=\([0-9A-Fa-f]*\).*/\1/p' | tr 'A-F' 'a-f')"
  [ -f "$leases" ] || return 0
  awk -F'[=",]' -v mac="$mac" '$5 == mac { print $3, $1 }' "$leases" | sort -n | tail -1 | cut -d' ' -f2
}

# VM_HOST from client.env (e.g. dev-acme.local, or a fixed IP) when it answers on the SSH
# port; otherwise the leased IP, so VMs without VM_HOST, or not yet announcing it, still work.
vm_address() {
  local host
  host="$(env_value VM_HOST)"
  if [ -n "$host" ]; then
    echo "$host" | grep -Eq '^[A-Za-z0-9.:-]+$' || { echo "Error: invalid VM_HOST: $host" >&2; exit 1; }
    if nc -z -G 3 "$host" 22 >/dev/null 2>&1; then
      echo "$host"
      return
    fi
  fi
  lease_ip
}

# Says so when VM_HOST is set but the leased IP had to be used instead.
note_fallback() { # address in use
  local host
  host="$(env_value VM_HOST)"
  if [ -n "$host" ] && [ "$1" != "$host" ]; then
    echo "Note: VM_HOST $host did not answer; used $1 from Parallels' DHCP leases." >&2
  fi
}
