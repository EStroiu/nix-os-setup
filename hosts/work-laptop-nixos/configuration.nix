{ pkgs, ... }:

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

  # Provides intel/ipu/ipu7ptl_fw.bin (linux-firmware).
  hardware.enableRedistributableFirmware = true;

  users.users.remarka.extraGroups = [ "video" ];

  environment.systemPackages = with pkgs; [
    libcamera # `cam -l` / `cam -c1 --capture=10` for testing
    snapshot  # simple camera app that talks PipeWire/libcamera
  ];

  # Optional: a plain V4L2 device ("Integrated Camera") for apps that only
  # enumerate /dev/video* (guvcview, some Electron apps, Zoom, ...).
  # The relay only opens the camera while something is reading from it.
  services.v4l2-relayd.instances.camera = {
    enable = true;
    cardLabel = "Integrated Camera";
    extraPackages = [ pkgs.libcamera ]; # provides the libcamerasrc GStreamer element
    input = {
      # Convert explicitly: the software ISP outputs RGB at 1920x1088 and ~58 fps,
      # while the relay declares NV12 1920x1080 @ 30 to the loopback device.
      pipeline = "libcamerasrc ! videoconvert ! videoscale ! videorate ! video/x-raw,format=NV12,width=1920,height=1080,framerate=30/1";
      format = "NV12";
      width = 1920;
      height = 1080;
      framerate = 30;
    };
  };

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

  # Brighter auto-exposure target for the camera (see imx471.yaml).
  environment.etc."libcamera/imx471.yaml".source = ./imx471.yaml;
  environment.sessionVariables.LIBCAMERA_SOFTISP_TUNING_FILE = "/etc/libcamera/imx471.yaml";
  systemd.user.services.pipewire.environment.LIBCAMERA_SOFTISP_TUNING_FILE = "/etc/libcamera/imx471.yaml";
  systemd.user.services.wireplumber.environment.LIBCAMERA_SOFTISP_TUNING_FILE = "/etc/libcamera/imx471.yaml";
  systemd.services.v4l2-relayd-camera.environment.LIBCAMERA_SOFTISP_TUNING_FILE = "/etc/libcamera/imx471.yaml";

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
