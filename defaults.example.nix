# Copy to ~/.config/dev-vm/defaults.nix (outside the repo) and fill in.
# Your personal defaults, shared by every VM. Clients can override any of these.
{ lib, ... }:
{
  devVm = {
    user = {
      name = lib.mkDefault "you";
      # Public keys allowed to SSH in, e.g. the contents of ~/.ssh/id_ed25519.pub
      sshKeys = lib.mkDefault [ ];
    };
    git = {
      name = lib.mkDefault "Your Name";
      email = lib.mkDefault "you@example.com";
    };
  };
}
