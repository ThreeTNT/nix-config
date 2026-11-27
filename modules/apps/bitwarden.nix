{
  flake.modules.darwin.bitwarden = {
    nixpkgs.config.permittedInsecurePackages = [
      "electron-39.8.10" # TODO: remove
    ];
    homebrew.casks = [ "bitwarden" ];
  };

  flake.modules.nixos.bitwarden = {
    nixpkgs.config.permittedInsecurePackages = [
      "electron-39.8.10" # TODO: remove
    ];
  };

  flake.modules.homeManager.bitwarden = { lib, pkgs, ... }: {
    # on darwin it comes from the homebrew cask instead
    home.packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.bitwarden-desktop ];
  };
}
