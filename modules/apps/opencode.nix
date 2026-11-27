{ inputs, ... }:
{
  flake.modules.homeManager.opencode = { pkgs, ... }: {
    home.packages = [
      inputs.opencode-nix.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
}
