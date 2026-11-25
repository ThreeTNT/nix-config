{ lib, ... }:
{
  flake.modules.nixos.ssh = {
    services.openssh = {
      enable = true;
      settings = {
        PermitRootLogin = lib.mkDefault "no";
      };
    };
  };

  flake.modules.darwin.ssh = {
    services.openssh.enable = true;
  };

  flake.modules.homeManager.ssh = { config, ... }: {
    programs.ssh = {
      enable = true;
      enableDefaultConfig = false;
    };

    home.file.".ssh".source = config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/ssh";

    xdg.configFile."ssh/config".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/ssh/config";
  };
}
