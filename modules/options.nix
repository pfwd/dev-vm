{ lib, ... }:
let
  inherit (lib) mkEnableOption mkOption types;
  enabledByDefault = description: mkEnableOption description // { default = true; };
in
{
  options.devVm = {
    client = mkOption {
      type = types.str;
      default = "generic";
      description = "Client name. Used for the hostname and the workspace directory.";
    };

    user = {
      name = mkOption { type = types.str; default = "dev"; description = "Login username."; };
      sshKeys = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Public keys allowed to SSH in.";
      };
    };

    git = {
      name = mkOption { type = types.str; default = ""; description = "Git author name."; };
      email = mkOption { type = types.str; default = ""; description = "Git author email."; };
    };

    desktop = mkOption {
      type = types.enum [ "gnome" "cinnamon" ];
      default = "gnome";
      description = "Desktop environment. Cinnamon runs on X11, which Parallels display resizing needs.";
    };

    browser = mkOption {
      type = types.enum [ "chrome" "chromium" ];
      default = "chrome";
      description = "The only browser installed. Also runs the web apps and is the default for links, whatever the desktop.";
    };

    apps = {
      keepassxc = enabledByDefault "KeePassXC password manager";
      outlook = mkEnableOption "Outlook (web app)";
      slack = mkEnableOption "Slack (web app)";
      teams = mkEnableOption "Microsoft Teams (web app)";
    };

    docker = {
      autoPrune = enabledByDefault "weekly removal of stopped containers, unused networks and dangling images";
      amd64Emulation = enabledByDefault "running linux/amd64 containers through QEMU";
      rosetta = mkEnableOption ''
        Apple Rosetta for linux/amd64 containers, registered by Parallels Tools
        (run `prlctl set <vm> --rosetta-linux on` on the Mac). Replaces QEMU and
        pins the 6.12 kernel, as newer kernels pass Rosetta an auxv entry it rejects'';
      hostPorts = mkOption {
        type = types.listOf types.port;
        default = [ ];
        example = [ 9003 ];
        description = "Host ports that containers may connect to, such as Xdebug's 9003. Opened on Docker bridges only.";
      };
      desktopSocket = mkEnableOption "Docker Desktop's /run/host-services/docker.proxy.sock path, for compose files written for macOS";
    };

    languages = {
      node = enabledByDefault "Node.js";
      python = enabledByDefault "Python";
      php = enabledByDefault "PHP and Composer";
      go = enabledByDefault "Go";
    };

    localCaDir = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "client/ca-certificates";
      description = "Folder in the home directory whose *.crt files Chrome should trust, for local HTTPS. Read on each update, so the certificates stay out of the repo.";
    };

    packages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Extra packages for this VM.";
    };

    vscode = {
      enable = lib.mapAttrs (_: entry: enabledByDefault "the ${entry.id} VS Code extension")
        (import ./vscode-catalog.nix);

      extensions = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "golang.go" ];
        description = "Extensions outside the catalogue, by publisher.name, from nixpkgs or vscode-marketplace.nix.";
      };
      settings = mkOption {
        type = types.attrsOf types.anything;
        default = { };
        description = "Extra VS Code settings, merged over the defaults.";
      };
    };

    env = mkOption {
      type = types.attrsOf types.str;
      default = { };
      description = "Session variables. These land in the world-readable Nix store, so never put secrets here.";
    };
  };
}
