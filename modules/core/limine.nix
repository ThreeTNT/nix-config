{
  flake.modules.nixos.limine = { config, ... }: {
    boot.loader = {
      efi = {
        # Important for a reason long since forgotten...
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };

      limine = {
        enable = true;
        resolution = config.host.monitor-res + "x32";
        efiSupport = config.host.firmware == "uefi";
        biosSupport = config.host.firmware == "bios";
        maxGenerations = 8;
      };
      timeout = 30;
    };

    catppuccin.limine.enable = true;
  };
}
