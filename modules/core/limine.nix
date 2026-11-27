{
  flake.modules.nixos.limine = { config, lib, ... }: {
    boot.loader = {
      efi = {
        # Important for a reason long since forgotten...
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };

      limine = {
        enable = true;
        resolution = lib.mkIf (config.host.display != null) (
          "${toString config.host.display.width}x${toString config.host.display.height}x32"
        );
        efiSupport = config.host.firmware == "uefi";
        biosSupport = config.host.firmware == "bios";
        maxGenerations = lib.mkDefault 8;
      };
      timeout = 30;
    };

    catppuccin.limine.enable = true;
  };
}
