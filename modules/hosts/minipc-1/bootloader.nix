{
  flake.modules.nixos.minipc-1 = {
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
