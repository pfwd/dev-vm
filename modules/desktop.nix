{ config, lib, pkgs, ... }:
let
  desktop = config.devVm.desktop;
in
{
  config = lib.mkMerge [
    {
      # Matches the Apple UK keyboard, where Shift+2 is @.
      services.xserver.xkb = {
        layout = "gb";
        variant = "mac";
      };
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
      };
      fonts.packages = with pkgs; [ jetbrains-mono meslo-lgs-nf noto-fonts noto-fonts-color-emoji ];
    }

    (lib.mkIf (desktop == "gnome") {
      services.displayManager.gdm.enable = true;
      services.desktopManager.gnome.enable = true;
      environment.sessionVariables.NIXOS_OZONE_WL = "1";
      environment.gnome.excludePackages = with pkgs; [ epiphany geary gnome-music gnome-tour totem ];
    })

    # X11, so Parallels Tools can resize the display with the window.
    (lib.mkIf (desktop == "cinnamon") {
      services.xserver.enable = true;
      services.xserver.displayManager.lightdm.enable = true;
      services.xserver.desktopManager.cinnamon.enable = true;
      services.displayManager.defaultSession = "cinnamon";
    })
  ];
}
