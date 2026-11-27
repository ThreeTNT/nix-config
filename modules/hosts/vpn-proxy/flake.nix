{ inputs, config, ... }:
{
  flake.nixosConfigurations.vpn-proxy = inputs.nixpkgs.lib.nixosSystem {
    modules = [ config.flake.modules.nixos.vpn-proxy ];
  };
}
