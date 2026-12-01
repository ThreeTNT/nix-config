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
    # No home-manager gnome-keyring service: NixOS's programs.niri already enables
    # services.gnome.gnome-keyring, whose PAM hook (pulled into greetd via `login`)
    # starts the daemon at login and unlocks the `login` keyring with the password.
    # A second daemon from home-manager just lost the D-Bus name race.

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
