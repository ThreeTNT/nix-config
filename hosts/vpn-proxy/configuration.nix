{ config, ... }:
{
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  time.timeZone = "America/Toronto";
  i18n.defaultLocale = "en_CA.UTF-8";
  i18n.extraLocaleSettings = {
    LC_TIME = "en_CA.UTF-8";
    LC_MONETARY = "en_CA.UTF-8";
    LC_MEASUREMENT = "en_CA.UTF-8";
  };

  security.sudo.wheelNeedsPassword = false;

  # headless VM: no bluetooth/audio/GUI bits (host-config: gui=false,
  # battery=false, gpu="none" — set in flake.nix)
  hardware.bluetooth.enable = false;

  imports = [
    ../../lena/lena.nix # lena: shell + keys
    ./lena.nix # lena: user completion (no sops extras here)
    ./agent.nix # agent: the ops account (bash)
    ./pia.nix # the PIA tunnel + forwarder stack (imports secrets/)
    ./network.nix
    ./hardware.nix
    ./bootloader.nix
  ];

  system.stateVersion = "26.05";
}
