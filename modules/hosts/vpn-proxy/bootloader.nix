# The VM boots GRUB from the MBR of /dev/sda (BIOS boot, as installed);
# kernels live on the /boot vfat partition mounted by hardware.nix.
{
  flake.modules.nixos.vpn-proxy =
    { ... }:
    {
      boot.loader = {
        grub = {
          enable = true;
          device = "/dev/sda";
        };
      };
    };
}
