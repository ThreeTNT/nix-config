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
      pia # PIA tunnels for the egress exit proxies only
    ]);

    # Seven PIA exits, proxy mode (background, the default): only the egress exit proxies bound to 172.31.255.<n> leave
    # through PIA; the trader, bookd and the pollers stay on the home IP. One region per tunnel and no fallbacks, and no
    # region shared with another PIA host ("Regions in use" in modules/network/pia.nix: rule 6 only sees one host).
    # Inside its region a tunnel still tries every server.
    # The closest regions, split with offsite-poller-1 so both stay low. Pings from here, 2026-12-30: Toronto
    # 5 ms, West Virginia, Baltimore, Virginia, North Carolina and Kentucky 20-21 ms, New Jersey (PIA "US East") 24 ms.
    # All but Toronto and New Jersey are PIA virtual locations (servers elsewhere, IPs in 151.240.0.0/16).
    # pia1 is the egress exit `marigold-pia` (egress-exit-pia.service binds 172.31.255.1); pia2-7 each need an exit unit
    # and an egress.toml entry in the weather repo.
    host.pia.tunnels = {
      pia1 = {
        region = "ca-toronto";
        sourceAddress = "172.31.255.1";
      };
      pia2 = {
        region = "us-west-virginia";
        sourceAddress = "172.31.255.2";
      };
      pia3 = {
        region = "us-newjersey";
        sourceAddress = "172.31.255.3";
      };
      pia4 = {
        region = "us-baltimore";
        sourceAddress = "172.31.255.4";
      };
      pia5 = {
        region = "us-virginia";
        sourceAddress = "172.31.255.5";
      };
      pia6 = {
        region = "us-north-carolina";
        sourceAddress = "172.31.255.6";
      };
      pia7 = {
        region = "us-kentucky";
        sourceAddress = "172.31.255.7";
      };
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
