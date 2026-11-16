# vpn-proxy: a Proxmox guest (ens18) on the LAN. Headless.
# The PIA interface + forwarder rules land here in the VPN step.
# 2026-11-15 incident: the vNIC's MAC changed under us (Proxmox-side) -> DHCP
# moved .184 -> .185 and every probe hit a stale address. Static now.
{ lib, ... }:
{
  networking.hostName = "vpn-proxy";

  # static identity on the LAN (was DHCP; the lease drift bricked access once)
  networking.interfaces.ens18.ipv4.addresses = [
    {
      address = "172.19.134.185";
      prefixLength = 22;
    }
  ];
  networking.defaultGateway = {
    address = "172.19.132.3";
    interface = "ens18";
  };
  networking.nameservers = [ "1.1.1.1" "8.8.8.8" ];
  networking.dhcpcd.enable = false;

  # the fleet core enables tailscale; this host opts out (no auth key, and the
  # tailnet coordinator situation is in flux — 2026-11-15)
  services.tailscale.enable = lib.mkForce false;

  # LAN VM behind NAT; the PIA step will add interface-scoped rules
  networking.firewall.enable = false;
}

