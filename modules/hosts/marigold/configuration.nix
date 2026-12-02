{ config, ... }:
let
  # the flake-parts config; the inner module's `config` is the NixOS one
  inherit (config.flake.modules) nixos homeManager;
in
{
  flake.modules.nixos.marigold = {
    imports = [
      ./_hardware-configuration.nix
    ]
    ++ (with nixos; [
      base
      catppuccin
      bluetooth
      avahi
      nix-ld
      lena-user
      rui-user
      agent-user
      lena-home
      lena-rbw
      pia # PIA tunnel for the egress exit proxy only
    ]);

    # Measured from marigold 2026-12-01 (ping to each region's WireGuard server): CA Toronto 5.5 ms,
    # CA Ontario 7 ms, CA Montreal 25 ms (Mexico, the old vpn-proxy pick, 65 ms).
    host.pia = {
      background = true; # the egress exit proxy only; the trader, bookd and the pollers stay on the home IP
      region = [
        "ca-toronto"
        "ca-ontario"
        "ca-montreal"
      ];
    };

    users.users.lena.extraGroups = [
      "dialout"
      "input"
      "i2c"
      "plugdev"
    ];

    # on top of lena's baseline (see modules/lena/home.nix)
    home-manager.users.lena.imports = with homeManager; [
      kitty
    ];

    system.stateVersion = "26.05";
  };
}
