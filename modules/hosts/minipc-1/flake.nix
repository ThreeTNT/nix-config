{ inputs, config, ... }:
{
  flake.nixosConfigurations.minipc-1 = inputs.nixpkgs.lib.nixosSystem {
    modules = [ config.flake.modules.nixos.minipc-1 ];
  };
}
