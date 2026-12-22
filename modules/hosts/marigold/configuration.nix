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

    # Five PIA exits, proxy mode (background, the default): only the egress exit proxies bound to 172.31.255.<n> leave
    # through PIA; the trader, bookd and the pollers stay on the home IP. One region per tunnel and no fallbacks, and no
    # region shared with another PIA host ("Regions in use" in modules/network/pia.nix: rule 6 only sees one host).
    # Inside its region a tunnel still tries every server.
    # Pings from Waterloo, 2026-12-05: Toronto 4-5 ms, Chicago 25 ms, New Jersey (PIA "US East") 25-27 ms. pia4 and
    # pia5 are PIA virtual locations (servers elsewhere, IPs in 151.240.0.0/16), 27 ms each from celosia.
    # pia1 is the egress exit `marigold-pia` (egress-exit-pia.service binds 172.31.255.1); pia2-5 each need an exit unit
    # and an egress.toml entry in the weather repo.
    host.pia.tunnels = {
      pia1 = {
        region = "ca-toronto";
        sourceAddress = "172.31.255.1";
      };
      pia2 = {
        region = "us-chicago";
        sourceAddress = "172.31.255.2";
      };
      pia3 = {
        region = "us-newjersey";
        sourceAddress = "172.31.255.3";
      };
      pia4 = {
        region = "us-wilmington";
        sourceAddress = "172.31.255.4";
      };
      pia5 = {
        region = "us-indiana";
        sourceAddress = "172.31.255.5";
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
