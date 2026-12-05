{ config, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  # The generic offsite-poller: a headless Linux box with lena (key-only admin, no
  # home-manager) and agent (the ops account). Nothing machine-specific goes here;
  # hostnames, hardware and boot live per machine in _machines/<n>/ (see flake.nix).
  flake.modules.nixos.offsite-poller =
    { ... }:
    {
      imports = with nixos; [
        base
        lena-user
        agent-user
        pia # PIA tunnels for the egress exit proxies only
      ];

      # The PIA tunnels (host.pia.tunnels) are set per machine in _machines/<n>/: no two PIA hosts may share a region,
      # so there's no shared default here. A poller without any runs no tunnel.

      # DHCP on whatever network it lands on; reach it over tailscale by hostname.
      # Tailscale needs a one-time interactive `sudo tailscale up` on a fresh machine.
      networking.useDHCP = true;

      # anything on the tailnet gets past the firewall; the LAN side stays ssh-only
      networking.firewall.trustedInterfaces = [ "tailscale0" ];
    };
}
