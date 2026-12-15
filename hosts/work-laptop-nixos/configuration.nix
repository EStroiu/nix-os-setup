
{ pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/laptop.nix
  ];

  # Machine identity
  networking.hostName = "work-laptop-nixos";

  # Kernel
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Bootloader
  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 5;
  };

  boot.loader.efi.canTouchEfiVariables = true;

  # Compatibility
  system.stateVersion = "26.05"; # Verify original installation value
}
