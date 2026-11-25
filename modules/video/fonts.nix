let
  common_fonts =
    pkgs: with pkgs; [
      nerd-fonts.hack
      nerd-fonts.iosevka

      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      noto-fonts-color-emoji

      stix-two

      paratype-pt-sans
      paratype-pt-serif
      paratype-pt-mono

      liberation_ttf

      corefonts
      vista-fonts

      dejavu_fonts

      fira-code
      fira-code-symbols
    ];
in
{
  flake.modules.nixos.fonts = { pkgs, ... }: {
    environment.systemPackages = common_fonts pkgs;
  };

  flake.modules.homeManager.fonts = { pkgs, ... }: {
    home.packages = with pkgs; [
      nerd-fonts.hack
      nerd-fonts.iosevka

      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      noto-fonts-color-emoji

      stix-two

      paratype-pt-sans
      paratype-pt-serif
      paratype-pt-mono

      liberation_ttf

      corefonts
      vista-fonts

      dejavu_fonts

      fira-code
      fira-code-symbols
    ];
  };
}
