{
  # TODO: add nixos and darwin versions

  flake.modules.homeManager.kitty = { config, ... }: {
    programs.kitty = {
      enable = true;
      shellIntegraton.mode = "enabled";

      xdg.configFile."kitty/kitty.conf".source =
        config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/kitty/kitty.conf";
    };
  };
}
