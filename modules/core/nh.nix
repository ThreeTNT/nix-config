{
  flake.modules.nixos.nh = { lib, ... }: {
    enable = true;
    flake = lib.mkDefault "/etc/nixos";
    clean = {
      enable = true;
      extraArgs = "--keep-since 7d --keep 3";
    };
  };

  # TODO: check, fix
  flake.modules.darwin.nh = { lib, ... }: {
    enable = true;
    flake = lib.mkDefault "/etc/nixos";
    clean = {
      enable = true;
      extraArgs = "--keep-since 7d --keep 3";
    };
  };
}
