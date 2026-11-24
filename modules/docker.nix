{ config, lib, pkgs, ... }:
{
  virtualisation.docker = {
    enable = true;
    autoPrune.enable = config.devVm.docker.autoPrune;
  };
  environment.systemPackages = [ pkgs.docker-compose pkgs.lazydocker ];

  networking.firewall.interfaces = lib.mkIf (config.devVm.docker.hostPorts != [ ]) (
    lib.genAttrs [ "docker0" "br-+" ] (_: { allowedTCPPorts = config.devVm.docker.hostPorts; })
  );

  systemd.tmpfiles.rules = lib.mkIf config.devVm.docker.desktopSocket [
    "d /run/host-services 0755 root root -"
    "L+ /run/host-services/docker.proxy.sock - - - - /run/docker.sock"
  ];

  boot.kernelPackages = lib.mkIf config.devVm.docker.rosetta pkgs.linuxPackages_6_12;

  # Parallels Tools registers Rosetta through /etc/binfmt.d and systemd-binfmt,
  # which NixOS only includes when it has registrations of its own.
  systemd.additionalUpstreamSystemUnits = lib.mkIf config.devVm.docker.rosetta [
    "proc-sys-fs-binfmt_misc.automount"
    "proc-sys-fs-binfmt_misc.mount"
    "systemd-binfmt.service"
  ];
  systemd.services.systemd-binfmt.after = lib.mkIf config.devVm.docker.rosetta [ "systemd-tmpfiles-setup.service" ];

  boot.binfmt = lib.mkIf (config.devVm.docker.amd64Emulation && !config.devVm.docker.rosetta) {
    emulatedSystems = [ "x86_64-linux" ];
    # Loads the interpreter at registration so it still resolves inside containers.
    registrations.x86_64-linux.fixBinary = true;
  };
}
