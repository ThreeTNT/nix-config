{ config, ... }:
let
  # the flake-parts config; the inner module's `config` is the NixOS one
  inherit (config.flake.modules) nixos homeManager;
in
{
  flake.modules.nixos.marigold = {
    imports = [
      ./_hardware-configuration.nix
    ]
    ++ (with nixos; [
      base
      catppuccin
      bluetooth
      avahi
      nix-ld
      lena-user
      rui-user
      agent-user
      lena-home
      lena-rbw
    ]);

    users.users.lena.extraGroups = [
      "dialout"
      "input"
      "i2c"
      "plugdev"
    ];

    # on top of lena's baseline (see modules/lena/home.nix)
    home-manager.users.lena.imports = with homeManager; [
      kitty
    ];

    system.stateVersion = "26.05";
  };
}
