{
  flake.modules.nixos.fish = {
    programs.fish.enable = true;
  };

  flake.modules.darwin.fish = {
    programs.fish.enable = true;
  };

  flake.modules.homeManager.fish = { config, ... }: {
    programs.fish.enable = true;

    xdg.configFile."fish".source = config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/fish";
  };
}
