{
  # File associations live in viewers.nix
  flake.modules.homeManager.dolphin = { pkgs, ... }: {
    home.packages = with pkgs; [
      kdePackages.qtsvg
      kdePackages.dolphin

      # image / pdf thumbnails
      kdePackages.kimageformats
      kdePackages.kdegraphics-thumbnailers
    ];
  };
}
