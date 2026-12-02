{ config, lib, pkgs, ... }:
let
  cfg = config.devVm;
in
{
  nixpkgs.config.allowUnfree = true;

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.trusted-users = [ "root" cfg.user.name ];
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  networking.hostName = "dev-${cfg.client}";
  networking.networkmanager.enable = true;

  # Announces the VM to the Mac as <hostName>.local, whatever IP it gets, so client.env
  # can set VM_HOST to a name that doesn't change. Only on the VM's own network adapter,
  # so Docker bridge addresses aren't announced; IPv4 only, the address the scripts use.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    ipv6 = false;
    allowInterfaces = [ "enp0s5" ];
    publish = {
      enable = true;
      addresses = true;
    };
  };

  time.timeZone = "Europe/London";
  i18n.defaultLocale = "en_GB.UTF-8";
  console.useXkbConfig = true;

  users.users.${cfg.user.name} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" ];
    openssh.authorizedKeys.keys = cfg.user.sshKeys;
    shell = pkgs.zsh;
  };
  programs.zsh.enable = true;

  # Runs prebuilt Linux binaries (VS Code language servers, Playwright browsers, ...)
  # that expect /lib/ld-linux-aarch64.so.1.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [ stdenv.cc.cc.lib zlib icu openssl ];
  };

  systemd.tmpfiles.rules = [
    "d /home/${cfg.user.name}/code 0755 ${cfg.user.name} users -"
    # NixOS only provides /bin/sh; Makefiles and scripts often hard-code /bin/bash.
    "L+ /bin/bash - - - - ${pkgs.bashInteractive}/bin/bash"
  ];

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  environment.sessionVariables = cfg.env;
  environment.systemPackages = with pkgs; [
    act
    ansible
    ansible-lint
    awscli2
    curl
    dive
    fd
    git
    gnumake
    gource
    htop
    imagemagick
    jdk
    jq
    just
    k9s
    kubernetes-helm
    kustomize
    libfido2
    llvm
    minikube
    mkcert
    nghttp2
    openssl
    pandoc
    restic
    ripgrep
    s3cmd
    subversion
    tmux
    tree
    unzip
    vim
    watchman
    wget
    yq-go
  ] ++ cfg.packages;

  system.stateVersion = "26.05";
}
