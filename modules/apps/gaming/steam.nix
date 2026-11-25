{
  flake.modules.nixos.steam = {
    programs.steam.enable = true;

    nixpkgs.config.packageOverrides = pkgs: {
      steam = pkgs.steam.override {
        extraPkgs =
          pkgs: with pkgs; [
            libxcursor
            libxi
            libxinerama
            libxscrnsaver
            libpng
            libpulseaudio
            libvorbis
            stdenv.cc.cc.lib
            libkrb5
            keyutils
          ];
      };
    };
  };

  flake.modules.homeManager.steam-modding = { pkgs, ... }: {
    home.packages = with pkgs; [
      ckan
      r2modman
    ];
  };
}
