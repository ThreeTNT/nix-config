{ inputs, config, ... }:
{
  flake.darwinConfigurations.hibiscus = inputs.nix-darwin.lib.darwinSystem {
    modules = [
      config.flake.modules.darwin.hibiscus
      { nixpkgs.hostPlatform = "aarch64-darwin"; }
    ];
  };
}
