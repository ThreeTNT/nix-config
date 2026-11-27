{ inputs, config, ... }:
{
  flake.nixosConfigurations.marigold = inputs.nixpkgs.lib.nixosSystem {
    modules = [ config.flake.modules.nixos.marigold ];
  };
}
