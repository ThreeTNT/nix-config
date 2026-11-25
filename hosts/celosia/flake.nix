{ inputs, ... }:
{
  flake.nixosConfigurations.celosia = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      ./configuration.nix
      ./hardware-configuration.nix
    ];
  };
}
