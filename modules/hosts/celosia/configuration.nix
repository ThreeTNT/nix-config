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
      pia # PIA tunnels for egress exit proxies only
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
        width = 3840;
        height = 2160;
        refresh = 240;
      };
      gpu = "nvidia";

      # Eight PIA exits, proxy mode (background, the default): only sockets bound to 172.31.255.<n> leave through PIA;
      # everything else on the desktop stays on the home IP. One region per tunnel, no fallbacks, none shared with
      # another PIA host ("Regions in use" in modules/network/pia.nix). marigold and offsite-poller-1 have the closest
      # regions; these are what's left, all still under 30 ms. pia1 and pia2 are physical; the rest are PIA virtual
      # locations (servers elsewhere, IPs in 151.240.0.0/16, each region its own /24). Pings from here, 2026-12-30.
      pia.tunnels =
        let
          # tunnel n binds 172.31.255.<n> (its exit proxy's EXIT_SOURCE_ADDRESS); n is written out per tunnel, never
          # taken from a position, so adding or removing one moves no other
          tunnel = n: region: {
            inherit region;
            sourceAddress = "172.31.255.${toString n}";
          };
        in
        {
          pia1 = tunnel 1 "us-brooklyn"; # 28 ms
          pia2 = tunnel 2 "us-new-york-city"; # 28 ms
          pia3 = tunnel 3 "us-maine"; # 23 ms
          pia4 = tunnel 4 "us-new-hampshire"; # 23 ms
          pia9 = tunnel 9 "us-ohio"; # 23 ms
          pia10 = tunnel 10 "us-pennsylvania"; # 23 ms
          pia11 = tunnel 11 "us-vermont"; # 23 ms
          pia12 = tunnel 12 "us-connecticut"; # 23 ms
        };
    };

    system.stateVersion = "25.11";
  };
}
