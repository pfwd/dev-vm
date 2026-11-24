{ config, lib, pkgs, ... }:
let
  cfg = config.devVm.languages;
in
{
  environment.systemPackages =
    lib.optionals cfg.node [ pkgs.nodejs_22 pkgs.pnpm pkgs.yarn ]
    ++ lib.optionals cfg.python [ pkgs.python3 pkgs.uv ]
    ++ lib.optionals cfg.php [ pkgs.php pkgs.php.packages.composer ]
    ++ lib.optionals cfg.go [ pkgs.go pkgs.gopls ];

  # Lets per-project flakes and .envrc files pin their own toolchains.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };
}
