
{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/laptop.nix
  ];

  # Machine identity
  networking.hostName = "work-laptop-nixos";

  # Intel IPU7 camera — Panther Lake
  hardware.ipu7 = {
    enable = true;
    platform = "ipu75xa";
  };

  users.users.remarka.extraGroups = [ "video" ];

  # Kernel
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Suppress kernel warnings on the login console
  boot.consoleLogLevel = 3;

  # Bootloader
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 5;
  };
  boot.loader.efi.canTouchEfiVariables = true;

  # Compatibility
  system.stateVersion = "26.05";
}

