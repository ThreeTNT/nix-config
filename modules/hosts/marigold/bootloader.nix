{
  flake.modules.nixos.marigold = {
    boot.loader = {
      efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };
      grub = {
        enable = true;
        efiSupport = true;
        device = "nodev";
        useOSProber = true;
      };
      timeout = 5;
    };
    catppuccin.grub.enable = true;
  };
}
