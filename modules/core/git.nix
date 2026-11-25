{
  flake.modules.nixos.git = { pkgs, ... }: {
    programs.git.enable = true;
    environment.systemPackages = with pkgs; [ delta ];
  };

  flake.modules.darwin.git = { pkgs, ... }: {
    environment.systemPackages = with pkgs; [
      git
      delta
    ];
  };

  flake.modules.homeManager.git = { config, ... }: {
    xdg.configFile."git/config".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/git/config";
  };
}
