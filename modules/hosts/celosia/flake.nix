{ inputs, config, ... }:
{
  flake.nixosConfigurations.celosia = inputs.nixpkgs.lib.nixosSystem {
    modules = [ config.flake.modules.nixos.celosia ];
  };
}
