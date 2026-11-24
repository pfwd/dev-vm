# dev-vm

Reproducible NixOS development VMs for Parallels on Apple Silicon, one per client.
The repo holds only the generic system; your personal defaults and every client's
config live outside it, in `~/.config/dev-vm`, and are never committed.

## Layout

| Path | What |
|---|---|
| `flake.nix`, `modules/` | The VM: desktop, Docker, languages, tools, VS Code, apps. Features are options under `devVm.*` (see `modules/options.nix`). |
| `clients/_template/` | Starting point for a client: `default.nix` (features) and `client.env.example` (private details). |
| `defaults.example.nix` | Starting point for your personal defaults. |
| `scripts/vm.sh` | Creates, installs or updates a VM from the Mac. |
| `scripts/migrate-account.sh` | Moves a repo, Docker volumes, images and home files from a Mac account into a VM. |
| `scripts/import-claude-history.sh` | Copies Claude Code history for a repo from a Mac account into a VM. |

Private, outside the repo:

```
~/.config/dev-vm/
  defaults.nix                  # your username, SSH key, Git identity
  clients/<client>/default.nix  # which features this client's VM has
  clients/<client>/client.env   # Git identity, key account, repos, VM name, files to migrate
```

## First-time setup

```bash
git config core.hooksPath .githooks        # blocks commits that mention a client or your email
mkdir -p ~/.config/dev-vm && chmod 700 ~/.config/dev-vm
cp defaults.example.nix ~/.config/dev-vm/defaults.nix   # then edit it
```

Docker Desktop must be running on the Mac: builds and the installer ISO are made in a container.

## A new client

```bash
mkdir -p ~/.config/dev-vm/clients/acme
cp clients/_template/default.nix ~/.config/dev-vm/clients/acme/
cp clients/_template/client.env.example ~/.config/dev-vm/clients/acme/client.env
# edit both, then:
./scripts/vm.sh acme
```

`vm.sh` creates the VM, asks for an encryption password (Parallels VM encryption, before
first boot), installs NixOS, imports the client's Git key from the Mac account named in
`client.env` and clones its repos into `~/code`. Keep the encryption password in your
password manager: it can't be recovered.

## Updating a VM

Edit the repo or the client's `default.nix`, then run `./scripts/vm.sh <client>` again.
It asks for the VM's encryption password when it needs to start the VM, and for the VM
user's password for `sudo`.

`./scripts/vm.sh generic` builds a VM with no client config.
