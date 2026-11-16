# vpn-proxy: a Proxmox guest (ens18, DHCP) on the LAN. Headless.
# The PIA interface + forwarder rules land here in the VPN step.
{ ... }:
{
  networking.hostName = "vpn-proxy";

  # DHCP on the single virtio NIC (the stock install's behavior)
  networking.useDHCP = true;

  # LAN VM behind NAT; the PIA step will add interface-scoped rules
  networking.firewall.enable = false;
}
