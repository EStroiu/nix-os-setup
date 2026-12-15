{ pkgs, ... }:

let
  niriPatched = pkgs.niri.overrideAttrs (oldAttrs: {
    postPatch = (oldAttrs.postPatch or "") + ''
      substituteInPlace resources/niri-session \
        --replace-fail \
          'systemctl --user import-environment' \
          'systemctl --user import-environment WAYLAND_DISPLAY DISPLAY XDG_SESSION_TYPE XDG_CURRENT_DESKTOP NIRI_SOCKET'
    '';
  });
in
{
  programs.niri = {
    enable = true;
    package = niriPatched;
  };

  # When Niri is launched through greetd/niri-session,
  # let it inherit the complete user environment/PATH.
  systemd.user.services.niri.enableDefaultPath = false;

  # Authorization prompts.
  security.polkit.enable = true;

  # Secret/keyring service for desktop applications.
  services.gnome.gnome-keyring.enable = true;

  # X11 compatibility for applications that do not support Wayland.
  environment.systemPackages = with pkgs; [
    xwayland-satellite
  ];
}
