{ config, ... }:
let
  inherit (config.flake.modules) darwin homeManager;
in
{
  flake.modules.darwin.hibiscus = { lib, ... }: {
    imports = with darwin; [
      base
      bitwarden
      lena-user
      lena-home
      lena-rbw
    ];

    networking.hostName = "hibiscus";
    networking.localHostName = "hibiscus";

    # system.defaults.NSGlobalDomain.AppleLanguages = [ "en-CA" ];
    # system.defaults.NSGlobalDomain.AppleLocale = "en_CA";
    # system.defaults.NSGlobalDomain.AppleMeasurementUnits = "Centimeters";
    # system.defaults.NSGlobalDomain.AppleMetricUnits = 1;

    programs.zsh.enable = true;

    environment.extraInit = lib.mkAfter ''
      eval "$(/opt/homebrew/bin/brew shellenv)"
    '';

    # on top of lena's baseline (see modules/lena/home.nix)
    home-manager.users.lena.imports = with homeManager; [
      kitty
      fonts
      spicetify
      prism-launcher
      steam-modding
      vesktop
      obsidian
      vscode
      firefox
      nextcloud
    ];

    system.stateVersion = 5;
  };
}
