{ config, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  # The generic offsite-poller: a headless Linux box with lena (key-only admin, no
  # home-manager) and agent (the ops account). Nothing machine-specific goes here;
  # hostnames, hardware and boot live per machine in _machines/<n>/ (see flake.nix).
  flake.modules.nixos.offsite-poller =
    { lib, ... }:
    {
      imports = with nixos; [
        base
        lena-user
        agent-user
        pia # PIA tunnel for the egress exit proxy only
      ];

      # The egress exit proxy only. Montreal first, so the pollers exit somewhere other than marigold's Toronto;
      # a machine can override either in its _machines/<n>/ (check candidates with `sudo pia-probe`).
      host.pia = {
        background = lib.mkDefault true;
        region = lib.mkDefault [
          "ca-montreal"
          "ca-toronto"
        ];
      };

      # DHCP on whatever network it lands on; reach it over tailscale by hostname.
      # Tailscale needs a one-time interactive `sudo tailscale up` on a fresh machine.
      networking.useDHCP = true;

      # anything on the tailnet gets past the firewall; the LAN side stays ssh-only
      networking.firewall.trustedInterfaces = [ "tailscale0" ];
    };
}
