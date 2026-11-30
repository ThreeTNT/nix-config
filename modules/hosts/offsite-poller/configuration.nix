{ config, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  # The generic offsite-poller: a headless Linux box with lena (key-only admin, no
  # home-manager) and agent (the ops account). Nothing machine-specific goes here;
  # hostnames, hardware and boot live per machine in _machines/<n>/ (see flake.nix).
  flake.modules.nixos.offsite-poller = {
    imports = with nixos; [
      base
      lena-user
      agent-user
    ];

    # DHCP on whatever network it lands on; reach it over tailscale by hostname.
    # Tailscale needs a one-time interactive `sudo tailscale up` on a fresh machine.
    networking.useDHCP = true;

    # anything on the tailnet gets past the firewall; the LAN side stays ssh-only
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };
}
