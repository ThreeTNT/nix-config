{
  flake.modules.nixos.nh = { lib, ... }: {
    programs.nh = {
      enable = true;
      flake = lib.mkDefault "/etc/nixos";
      clean = {
        enable = true;
        extraArgs = "--keep-since 7d --keep 3";
      };
    };
  };

  # nix-darwin has no programs.nh module: install it directly and let nix.gc clean up
  flake.modules.darwin.nh = { lib, pkgs, ... }: {
    environment.systemPackages = [ pkgs.nh ];
    environment.variables.NH_FLAKE = lib.mkDefault "/Users/lena/nix-config";

    nix.gc = {
      automatic = true;
      # launchd calendar interval: 00:00 on the 1st of each month (as hibiscus had it)
      interval = {
        Day = 1;
        Hour = 0;
        Minute = 0;
      };
      options = "--delete-older-than 7d";
    };
  };
}
