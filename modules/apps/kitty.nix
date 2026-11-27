{
  # TODO: add nixos and darwin versions

  flake.modules.homeManager.kitty = { config, pkgs, ... }: {
    # Not programs.kitty: it generates kitty.conf, which comes from dots instead.
    # kitty's built-in shell integration auto-injects into fish.
    home.packages = [ pkgs.kitty ];

    xdg.configFile."kitty/kitty.conf".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/kitty/kitty.conf";
  };
}
