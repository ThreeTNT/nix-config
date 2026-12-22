{
  flake.modules.nixos.fish = {
    programs.fish.enable = true;
    # NixOS's default environment.shellAliases adds `alias ls 'ls --color=tty'` to /etc/fish/config.fish, which fish
    # sources after ~/.config/fish/conf.d, so it would replace the eza alias in dots/fish/conf.d/lena.fish. ll and l
    # stay: they call ls, so they go through eza too.
    programs.fish.shellAliases.ls = null;
  };

  flake.modules.darwin.fish = {
    programs.fish.enable = true;
  };

  flake.modules.homeManager.fish = { config, ... }: {
    # home-manager keeps generating config.fish: it carries the session vars and
    # the hooks other modules inject (starship, direnv, completions). lena's own
    # init lives in dots and is picked up from conf.d.
    programs.fish.enable = true;

    xdg.configFile."fish/conf.d/lena.fish".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/fish/conf.d/lena.fish";
  };
}
