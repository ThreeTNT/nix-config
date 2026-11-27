{
  flake.modules.homeManager.marktext = { pkgs, ... }: {
    home.packages = [ pkgs.marktext ];
  };
}
