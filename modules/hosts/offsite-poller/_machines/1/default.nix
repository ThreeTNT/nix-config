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

  system.stateVersion = "26.05";
}
