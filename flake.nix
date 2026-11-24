{
  description = "Reproducible NixOS development VM for Parallels on Apple Silicon";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # Only for fast-moving tools that stable lags on (see the overlay below).
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, nixpkgs-unstable, home-manager, disko, ... }:
    let
      inherit (nixpkgs) lib;

      unstable = import nixpkgs-unstable {
        system = "aarch64-linux";
        config.allowUnfree = true;
      };

      # Claude Code moves faster than a stable release; new plugin and settings
      # formats from other machines need a current version.
      latestTools = {
        nixpkgs.overlays = [
          (final: prev: {
            claude-code = unstable.claude-code;
            vscode-extensions = prev.vscode-extensions // {
              anthropic = prev.vscode-extensions.anthropic // {
                claude-code = unstable.vscode-extensions.anthropic.claude-code;
              };
            };
          })
        ];
      };

      mkVm = clientModule: lib.nixosSystem {
        system = "aarch64-linux";
        modules = [
          disko.nixosModules.disko
          home-manager.nixosModules.home-manager
          latestTools
          ./modules
        ] ++ localDefaults ++ [ clientModule ];
      };

      # Personal defaults and client configs live outside the repo, in ~/.config/dev-vm.
      # scripts/vm.sh copies them into ./local of a staged build tree, so they never
      # appear in the repo; a plain checkout only has the generic VM.
      localDefaults = lib.optional (builtins.pathExists ./local/defaults.nix) ./local/defaults.nix;
      clientNames =
        if builtins.pathExists ./local/clients
        then lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./local/clients))
        else [ ];

      genericVm = mkVm { };

      clientVms = lib.genAttrs clientNames (name: mkVm {
        imports = [ (./local/clients + "/${name}") ];
        devVm.client = name;
      });
    in
    {
      nixosConfigurations = clientVms // {
        generic = genericVm;

        # Boot ISO that accepts your SSH key, so scripts/vm.sh can drive the install.
        installer = lib.nixosSystem {
          system = "aarch64-linux";
          modules = [
            "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
            {
              nix.settings.experimental-features = [ "nix-command" "flakes" ];
              systemd.services.sshd.wantedBy = lib.mkForce [ "multi-user.target" ];
              users.users.root.openssh.authorizedKeys.keys = genericVm.config.devVm.user.sshKeys;
            }
          ];
        };
      };
    };
}
