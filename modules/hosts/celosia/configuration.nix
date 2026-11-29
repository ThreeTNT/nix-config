{ config, ... }:
let
  # the flake-parts config; the inner module's `config` is the NixOS one
  inherit (config.flake.modules) nixos homeManager;
in
{
  # Desktop: niri + DMS on an RTX 4090, streamed with Sunshine.
  flake.modules.nixos.celosia = { config, pkgs, ... }: {
    imports = [
      ./_hardware-configuration.nix
    ]
    ++ (with nixos; [
      base
      catppuccin
      limine
      bluetooth
      avahi
      printing
      sound
      nix-ld
      nvidia-gpu
      niri
      dms-greeter
      steam
      flatpak
      bitwarden
      openlinkhub
      lena-user
      rui-user
      lena-home
      lena-rbw
    ]);

    users.users.lena.extraGroups = [
      "dialout"
      "input"
      "video"
      "i2c"
      "plugdev"
      "lpadmin"
    ];

    # on top of lena's baseline (see modules/lena/home.nix)
    home-manager.users.lena.imports = with homeManager; [
      cursors
      fonts
      gtk
      qt
      kde-colors
      gui-utils
      kitty
      niri
      dms-niri
      spicetify
      prism-launcher
      steam-modding
      vesktop
      obsidian
      nextcloud
      vscode
      firefox
      thunderbird
      bitwarden
      openlinkhub
      crosshair
      wechat
      opencode
      dolphin
      viewers
      libreoffice
      marktext
    ];

    # crosshair overlay as a user service; only visible while Sober (Roblox) is focused
    home-manager.users.lena.programs.crosshair = {
      enable = true;
      tray.enable = true;
    };

    environment.systemPackages = [
      pkgs.libnotify # starship cmd_duration notifications (notify-send)
    ];

    boot.kernelPackages = pkgs.linuxPackages_latest;

    # the same driver as hardware.nvidia (the default nvidia_x11 can be a different version)
    programs.nix-ld.libraries = [ config.hardware.nvidia.package ];

    boot.loader.limine = {
      maxGenerations = 10;
      extraEntries = ''
        /Windows
          protocol: efi
          path: boot():/EFI/Microsoft/Boot/bootmgfw.efi
      '';
    };

    host = {
      display = {
        width = 3440;
        height = 1440;
        refresh = 99.997; # 100-ish?
      };
      gpu = "nvidia";
    };

    system.stateVersion = "25.11";
  };
}
