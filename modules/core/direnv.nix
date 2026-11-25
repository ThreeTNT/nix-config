{
  # TODO: add nixos and darwin variations

  flake.modules.homeManager.direnv = {
    programs.direnv = {
      enable = true;
      silent = false;
      nix-direnv.enable = true;
    };
  };
}
