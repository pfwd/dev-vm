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
  home-manager.users.${cfg.user.name}.programs.vscode = {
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
}
