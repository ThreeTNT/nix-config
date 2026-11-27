{
  flake.modules.nixos.options = { pkgs, lib, ... }: {
    options.host = {
      display = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.submodule {
            options = {
              width = lib.mkOption { type = lib.types.ints.positive; };
              height = lib.mkOption { type = lib.types.ints.positive; };
              refresh = lib.mkOption {
                type = lib.types.float;
                default = 60.0;
              };
            };
          }
        );
        default = null; # nullOr has no implicit value, so say it explicitly
        description = "Primary display, or null for a headless machine";
      };

      firmware = lib.mkOption {
        type = lib.types.enum [
          "uefi"
          "bios"
          "iboot" # Apple's boot firmware, apparently.
        ];
        default = if pkgs.stdenv.hostPlatform.isx86 then "uefi" else "iboot";
        description = "Type of firmware used to boot the system";
      };

      gpu = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.enum [
            "amd"
            "nvidia"
            "intel"
          ]
        );
        default = null;
        description = "GPU vendor";
      };
    };
  };

  flake.modules.homeManager.options = { config, lib, ... }: {
    options.my.dots = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/nix-config/dots";
      description = "Absolute path of the checked-out dots/ folder; files are symlinked from here, not copied into the store";
    };
  };
}
