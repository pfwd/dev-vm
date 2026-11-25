{ config, lib, pkgs, ... }:
let
  cfg = config.devVm;
in
{
  home-manager.users.${cfg.user.name} = {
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

    # Makes ~/.config/gh/config.yml read-only, so `gh config set` won't work;
    # `gh auth login` still does, as it writes hosts.yml.
    programs.gh = {
      enable = true;
      extensions = [ pkgs.gh-stack ];
    };
  };
}
