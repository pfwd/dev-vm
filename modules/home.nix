{ config, lib, pkgs, ... }:
let
  cfg = config.devVm;

  catalog = import ./vscode-catalog.nix;

  enabledExtensions = lib.concatLists (lib.mapAttrsToList
    (key: entry: lib.optionals cfg.vscode.enable.${key} ([ entry.id ] ++ entry.requires or [ ]))
    catalog);

  marketplace = import ./vscode-marketplace.nix { inherit lib pkgs; };

  extension = name:
    marketplace.${name} or (lib.getAttrFromPath (lib.splitString "." name) pkgs.vscode-extensions);
in
{
  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";

    # Home Manager's lib, which adds lib.hm to the nixpkgs one.
    users.${cfg.user.name} = { lib, ... }: {
      home.stateVersion = "26.05";

      programs.git = {
        enable = true;
        # Written by scripts/provision.sh from the private client env file.
        includes = [{ path = "~/.config/git/client.inc"; }];
        settings = {
          user = lib.filterAttrs (_: value: value != "") { inherit (cfg.git) name email; };
          init.defaultBranch = "main";
          pull.rebase = true;
        };
      };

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

      programs.vscode = {
        enable = true;
        profiles.default = {
          extensions = map extension (lib.unique (enabledExtensions ++ cfg.vscode.extensions));
          keybindings = [
            # Newline in the Claude Code terminal (as set by its /terminal-setup).
            {
              key = "shift+enter";
              command = "workbench.action.terminal.sendSequence";
              args.text = "\\\r\n";
              when = "terminalFocus";
            }
            # With Parallels mapping Cmd+C/V to Ctrl+C/V, the terminal copies and pastes like
            # macOS: Ctrl+C copies a selection (and still interrupts when nothing is selected).
            {
              key = "ctrl+v";
              command = "workbench.action.terminal.paste";
              when = "terminalFocus";
            }
            {
              key = "ctrl+c";
              command = "workbench.action.terminal.copySelection";
              when = "terminalFocus && terminalTextSelected";
            }
          ];
          userSettings = {
            "claudeCode.preferredLocation" = "panel";
            "claudeCode.useTerminal" = true;
            "git.blame.editorDecoration.enabled" = false;
            "git.blame.statusBarItem.enabled" = false;
            "makefile.configureOnOpen" = true;
            "terminal.integrated.gpuAcceleration" = "off";
            "terminal.integrated.mouseWheelScrollSensitivity" = 3;
            "editor.fontFamily" = "JetBrains Mono";
            "editor.formatOnSave" = true;
            "extensions.autoUpdate" = false;
            "telemetry.telemetryLevel" = "off";
            "terminal.integrated.fontFamily" = "MesloLGS NF";
            "update.mode" = "none";
          } // lib.optionalAttrs cfg.vscode.enable.sqlite {
            # The extension's bundled binaries are x86 only.
            "sqlite.sqlite3" = "${lib.getBin pkgs.sqlite}/bin/sqlite3";
          } // cfg.vscode.settings;
        };
      };

      home.file."workspace/${cfg.client}/.keep".text = "";
    };
  };
}
