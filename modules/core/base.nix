{ inputs, config, ... }:
let
  inherit (config.flake.modules) nixos generic;
in
{
  # What every NixOS host gets (formerly common.nix + core/). Imports the upstream
  # home-manager and sops-nix modules too: they're plain functions, so they must be
  # imported exactly once per system, and this is the one place that does it.
  flake.modules.nixos.base = {
    imports = [
      inputs.home-manager.nixosModules.home-manager
      inputs.sops-nix.nixosModules.sops
      generic.nix-settings
    ]
    ++ (with nixos; [
      options
      basic-utils
      git
      fish
      ssh
      tailscale
      resolved
      locale
      passwordless-sudo
      nh
    ]);

    # every host decrypts its sops secrets with its own ssh host key
    sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  };

  flake.modules.darwin.base = {
    imports = [
      inputs.home-manager.darwinModules.home-manager
      inputs.sops-nix.darwinModules.sops
      generic.nix-settings
    ]
    ++ (with config.flake.modules.darwin; [
      basic-utils
      git
      fish
      ssh
      tailscale
      locale
      nh
    ]);
  };
}
