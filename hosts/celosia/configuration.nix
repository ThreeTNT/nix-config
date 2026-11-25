{
  pkgs,
  config,
  ...
}:
{

  time.timeZone = "America/Toronto";
  i18n.defaultLocale = "en_CA.UTF-8";
  i18n.extraLocaleSettings = {
    LC_TIME = "en_CA.UTF-8";
    LC_MONETARY = "en_CA.UTF-8";
    LC_MEASUREMENT = "en_CA.UTF-8";
  };

  programs.nix-ld.libraries = [ config.boot.kernelPackages.nvidia_x11 ];

  host = {
    display = {
      width = 3440;
      height = 1440;
      refresh = 99.997; # 100-ish?
    };
    gpu = "nvidia";
  };

  modules = with config.flake.modules.nixos; [
    fish
    niri
  ];

  # TODO: put in modules
  security.sudo.wheelNeedsPassword = false;

  hardware.bluetooth.enable = true;
  services.blueman.enable = true;

  catppuccin.enable = true;
  catppuccin.autoEnable = false;

  system.stateVersion = "25.11";
}
