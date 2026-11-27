{ config, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  # Headless Proxmox VM running the PIA tunnel + forwarder (pia.nix). lena is a plain
  # key-only admin here (no home-manager); `agent` is the ops account (modules/agent).
  flake.modules.nixos.vpn-proxy = {
    imports = [
      ./_hardware-configuration.nix
    ]
    ++ (with nixos; [
      base
      lena-user
      rui-user
      agent-user
    ]);

    system.stateVersion = "26.05";
  };
}
