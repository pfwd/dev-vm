{ config, lib, pkgs, ... }:
let
  cfg = config.devVm.apps;
  browser = {
    chrome = pkgs.google-chrome;
    chromium = pkgs.chromium;
  }.${config.devVm.browser};

  # Outlook, Slack and Teams have no native arm64 Linux client, so each runs as
  # an isolated browser app window with its own profile.
  mkWebApp = { name, desktopName, url }:
    let
      launcher = pkgs.writeShellScriptBin name ''
        exec ${lib.getExe browser} \
          --app=${url} \
          --class=${name} \
          --user-data-dir="''${XDG_DATA_HOME:-$HOME/.local/share}/webapps/${name}" \
          "$@"
      '';
      desktopItem = pkgs.makeDesktopItem {
        inherit name desktopName;
        exec = "${name} %U";
        icon = "internet-chat";
        startupWMClass = name;
        categories = [ "Network" "InstantMessaging" ];
      };
    in
    pkgs.symlinkJoin {
      name = "${name}-webapp";
      paths = [ launcher desktopItem ];
    };
in
{
  environment.systemPackages =
    [ browser pkgs.claude-code ]
    ++ lib.optional cfg.keepassxc pkgs.keepassxc
    ++ lib.optional cfg.outlook (mkWebApp {
      name = "outlook";
      desktopName = "Outlook";
      url = "https://outlook.office.com/mail/";
    })
    ++ lib.optional cfg.slack (mkWebApp {
      name = "slack";
      desktopName = "Slack";
      url = "https://app.slack.com/client";
    })
    ++ lib.optional cfg.teams (mkWebApp {
      name = "teams";
      desktopName = "Microsoft Teams";
      url = "https://teams.microsoft.com";
    });
}
