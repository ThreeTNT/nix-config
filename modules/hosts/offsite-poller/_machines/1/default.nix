# offsite-poller-1: Proxmox VM (formerly vpn-proxy).
{ nixos, ... }:
{
  imports = [
    ./hardware-configuration.nix
  ]
  ++ (with nixos; [
    nix-ld
  ]);

  # BIOS boot: GRUB in the MBR of /dev/sda, kernels on the /boot vfat partition
  boot.loader.grub = {
    enable = true;
    device = "/dev/sda";
  };

  # Five PIA exits, proxy mode (background, the default): only the egress exit proxies bound to 172.31.255.<n> leave
  # through PIA. One region per tunnel and no fallbacks, and no region shared with another PIA host ("Regions in use"
  # in modules/network/pia.nix: rule 6 only sees one host). Inside its region a tunnel still tries every server.
  # Pings from Waterloo, 2026-12-05: Ontario 4-5 ms, Montreal 23-28 ms, Washington DC 26-28 ms. pia4 and pia5 are PIA
  # virtual locations (servers elsewhere, IPs in 151.240.0.0/16), 27 ms each from celosia. pia1 is the egress exit
  # `offsite-pia` (bound to 172.31.255.1); pia2-5 each need an exit unit and an egress.toml entry in the weather repo.
  host.pia.tunnels = {
    pia1 = {
      region = "ca-montreal";
      sourceAddress = "172.31.255.1";
    };
    pia2 = {
      region = "ca-ontario";
      sourceAddress = "172.31.255.2";
    };
    pia3 = {
      region = "us-washington-dc";
      sourceAddress = "172.31.255.3";
    };
    pia4 = {
      region = "us-michigan";
      sourceAddress = "172.31.255.4";
    };
    pia5 = {
      region = "us-rhode-island";
      sourceAddress = "172.31.255.5";
    };
  };

  system.stateVersion = "26.05";
}
