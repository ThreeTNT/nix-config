{
  flake.modules.homeManager.prism-launcher = { pkgs, ... }: {
    home.packages = with pkgs; [
      (pkgs.prismlauncher.override {
        additionalLibs = with pkgs; [
          nss
          nspr
          alsa-lib
          at-spi2-atk
          cups
          pango
          cairo
        ];
      })
      pkgs.openal-soft
    ];
  };
}
