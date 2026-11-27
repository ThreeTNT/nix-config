{ config, ... }:
{
  flake.modules.nixos.sound = {
    services.pipewire = {
      enable = true;
      # bridges
      alsa.enable = true;
      alsa.support32Bit = true; # 32-bit games (steam)
      pulse.enable = true;
    };
    services.pulseaudio.enable = false;
    # lets pipewire get realtime scheduling and avoids crackling under load
    security.rtkit.enable = true;

    home-manager.sharedModules = [ config.flake.modules.homeManager.sound ];
  };

  flake.modules.homeManager.sound = { pkgs, ... }: {
    # this auto adds playerctl to home.packages
    services.playerctld.enable = true;
    home.packages = with pkgs; [
      pwvucontrol
    ];
  };
}
