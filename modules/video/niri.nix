{ inputs, ... }:
{
  flake.modules.nixos.niri = { pkgs, ... }: {
    nixpkgs.overlays = [
      inputs.niri-nix.overlays.niri
    ];

    programs.niri = {
      enable = true;
      package = inputs.niri-nix.packages.${pkgs.stdenv.hostPlatform.system}.niri-unstable;
    };

    xdg.portal = {
      enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-wlr ];
    };

    environment.sessionVariables = {
      WLR_NO_HARDWARE_CURSORS = "1";
      QT_QPA_PLATFORM = "wayland";
    };
  };

  flake.modules.homeManager.niri = { config, pkgs, ... }: {
    # secret service for the session (was enabled by niri-flake's home-manager module)
    services.gnome-keyring.enable = true;

    # a user service tied to graphical-session.target rather than spawn-at-startup:
    # the tray isn't a Wayland client, so it outlived niri and doubled up on re-login
    services.tailscale-systray.enable = true;

    home.packages = [
      pkgs.xwayland-satellite
      (pkgs.callPackage ../../packages/nscratch.nix { }) # scratchpad binds in config.kdl
    ];

    xdg.configFile."niri/config.kdl".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/niri/config.kdl";
  };
}
