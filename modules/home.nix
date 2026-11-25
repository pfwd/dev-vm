{ config, lib, pkgs, ... }:
let
  cfg = config.devVm;
in
{
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";

    # Home Manager's lib, which adds lib.hm to the nixpkgs one.
    users.${cfg.user.name} = { lib, ... }: {
      home.stateVersion = "26.05";

      programs.zsh = {
        enable = true;
        autosuggestion.enable = true;
        syntaxHighlighting.enable = true;
        oh-my-zsh = {
          enable = true;
          plugins = [ "docker" "docker-compose" "git" "node" "npm" "python" "sudo" ];
        };
        plugins = [{
          name = "powerlevel10k";
          src = pkgs.zsh-powerlevel10k;
          file = "share/zsh/themes/powerlevel10k/powerlevel10k.zsh-theme";
        }];
        initContent = lib.mkMerge [
          (lib.mkBefore ''
            if [[ -r "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
              source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
            fi
          '')
          (lib.mkAfter "source ~/.p10k.zsh")
        ];
      };
      home.file.".p10k.zsh".source = ../config/p10k.zsh;

      home.activation.trustLocalCa = lib.mkIf (cfg.localCaDir != null) (
        lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          ca_dir="$HOME/${cfg.localCaDir}"
          nssdb="sql:$HOME/.pki/nssdb"
          if [ -d "$ca_dir" ]; then
            run mkdir -p "$HOME/.pki/nssdb"
            if [ ! -f "$HOME/.pki/nssdb/cert9.db" ]; then
              run ${pkgs.nssTools}/bin/certutil -d "$nssdb" -N --empty-password
            fi
            for crt in "$ca_dir"/*.crt; do
              [ -f "$crt" ] || continue
              run ${pkgs.nssTools}/bin/certutil -d "$nssdb" -A -t "C,," -n "dev-vm $(basename "$crt" .crt)" -i "$crt"
            done
          fi
        '');

      # Set here so the default browser doesn't depend on the desktop environment.
      xdg.mimeApps = {
        enable = true;
        defaultApplications = lib.genAttrs [
          "text/html"
          "application/xhtml+xml"
          "x-scheme-handler/http"
          "x-scheme-handler/https"
          "x-scheme-handler/about"
          "x-scheme-handler/unknown"
        ] (_: "${if cfg.browser == "chrome" then "google-chrome" else "chromium-browser"}.desktop");
      };
      dconf.settings."org/gnome/desktop/interface".monospace-font-name = "MesloLGS NF 11";

      home.file."workspace/${cfg.client}/.keep".text = "";
    };
  };
}
