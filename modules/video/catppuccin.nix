{ inputs, ... }:
let
  # ports are enabled one by one (catppuccin.<port>.enable), not automatically
  settings = {
    enable = true;
    autoEnable = false;
    flavor = "mocha";
    accent = "mauve";
  };
in
{
  # The upstream modules are plain functions, so the module system can't dedupe
  # them: import these wrappers exactly once per system / per user.
  flake.modules.nixos.catppuccin = {
    imports = [ inputs.catppuccin.nixosModules.default ];
    catppuccin = settings;
  };

  flake.modules.homeManager.catppuccin = {
    imports = [ inputs.catppuccin.homeModules.catppuccin ];
    catppuccin = settings;
  };
}
