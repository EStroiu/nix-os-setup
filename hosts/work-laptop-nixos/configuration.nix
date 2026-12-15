{ config, pkgs, ... }:

let
  # libcamera whose software ISP can apply digital gain (capped by
  # maxDigitalGain in imx471.yaml). The IMX471 tops out at ~17 ms exposure and
  # 4.6x analogue gain, so indoors stock libcamera 0.8.0 stays dark.
  # Only its IPA module is used, via LIBCAMERA_IPA_MODULE_PATH, so PipeWire
  # and the browsers do not have to be rebuilt.
  libcameraDigitalGain = pkgs.libcamera.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./libcamera-softisp-digital-gain.patch ];
  });

  # IPU7 driver modules (intel-ipu7, intel-ipu7-isys) with the snoop fix.
  ipu7Snoop = config.boot.kernelPackages.callPackage (
    { stdenv, kernel, kernelModuleMakeFlags }:
    stdenv.mkDerivation {
      pname = "ipu7-isys-snoop";
      inherit (kernel) version src;

      nativeBuildInputs = kernel.moduleBuildDependencies;

      # Only unpack the driver directory, not the whole kernel tree.
      unpackPhase = ''
        runHook preUnpack
        tar -xf $src --wildcards --strip-components=1 '*/drivers/staging/media/ipu7/*'
        runHook postUnpack
      '';
      sourceRoot = ".";

      patches = [ ./ipu7-isys-snoop.patch ];

      # Build and install through Kbuild with nixpkgs' module flags, so the
      # modules get the per-module certificates NixOS expects (.ko.cer).
      makeFlags = kernelModuleMakeFlags ++ [
        "-C"
        "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
        "CONFIG_VIDEO_INTEL_IPU7=m"
        "INSTALL_MOD_PATH=${placeholder "out"}"
        # "updates" is searched before the stock kernel modules by depmod.
        "INSTALL_MOD_DIR=updates"
      ];
      preBuild = ''
        makeFlagsArray+=("M=$PWD/drivers/staging/media/ipu7")
      '';
      buildFlags = [ "modules" ];
      installTargets = [ "modules_install" ];
      enableParallelBuilding = true;
    }
  ) { };

  cameraEnv = {
    LIBCAMERA_SOFTISP_TUNING_FILE = "/etc/libcamera/imx471.yaml";
    LIBCAMERA_IPA_MODULE_PATH = "${libcameraDigitalGain}/lib/libcamera/ipa";
  };
in
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/laptop.nix
  ];

  # Machine identity
  networking.hostName = "work-laptop-nixos";

  # ---------------------------------------------------------------------------
  # Camera — ThinkPad X1 Carbon Gen 14 (Panther Lake, IPU 7.5, Sony IMX471)
  #
  # Uses the upstream open stack: in-kernel IPU7 ISYS + imx471 sensor driver,
  # and libcamera's software ISP, exposed to apps through PipeWire.
  #
  # Do NOT enable hardware.ipu7 here: Intel's camera HAL has no scheduler
  # profile for the IMX471 graph (graphId 100005), so icamerasrc cannot stream
  # on this sensor, and its relay competes with libcamera for the device.
  # ---------------------------------------------------------------------------

  # Linux >= 7.3 is required: it is the first release with drivers/media/i2c/imx471.c,
  # the TBE20A0 entry in ipu-bridge and the int3472 "vana" power-enable quirk.
  # (Linux 7.4 additionally adds the VD55G1 IR camera, ACPI TBE20A1.)
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Fix the orange/blue horizontal dashes around moving objects: the IPU7 driver
  # lets the camera write frames without keeping CPU caches coherent, so parts
  # of older frames show through. The one-line fix is accepted upstream
  # (Cc: stable) but in no released kernel yet. Instead of patching (and
  # recompiling) the whole kernel, only the two IPU7 modules are rebuilt from
  # the kernel's own source (about a minute) and take precedence over the
  # stock ones. Drop this once `linuxPackages_latest` contains the fix.
  boot.extraModulePackages = [ ipu7Snoop ];

  # Provides intel/ipu/ipu7ptl_fw.bin (linux-firmware).
  hardware.enableRedistributableFirmware = true;

  users.users.remarka.extraGroups = [ "video" ];

  environment.systemPackages = with pkgs; [
    libcamera # `cam -l` / `cam -c1 --capture=10` for testing
    snapshot  # simple camera app that talks PipeWire/libcamera
  ];

  # Hide the 32 raw IPU7 capture nodes (/dev/video0-31, "ipu7") from PipeWire.
  # They only carry raw Bayer data, give a black picture in apps, and are not
  # needed by libcamera's WirePlumber monitor (which opens them directly).
  services.pipewire.wireplumber.extraConfig."50-hide-ipu7-raw-nodes" = {
    "monitor.v4l2.rules" = [
      {
        matches = [
          { "device.name" = "~v4l2_device.pci-0000_00_05.0*"; }
          { "device.product.name" = "ipu7"; }
        ];
        actions.update-props."device.disabled" = true;
      }
    ];
  };

  # Brightness/noise knobs live in imx471.yaml.
  environment.etc."libcamera/imx471.yaml".source = ./imx471.yaml;
  environment.sessionVariables = cameraEnv;
  systemd.user.services.pipewire.environment = cameraEnv;
  systemd.user.services.wireplumber.environment = cameraEnv;

  # Firefox: use the camera through PipeWire (libcamera) instead of opening
  # /dev/video* directly, which only finds the raw "ipu7" nodes.
  programs.firefox.preferences."media.webrtc.camera.allow-pipewire" = true;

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
