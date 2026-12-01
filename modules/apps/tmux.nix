{
  # tmux, themed by catppuccin (needs homeManager.catppuccin), with sessions that
  # survive reboots: resurrect saves/restores them, continuum does it automatically
  # (saves every 10 min, restores when the tmux server first starts after a boot).
  flake.modules.homeManager.tmux =
    { lib, pkgs, ... }:
    {
      programs.tmux = {
        enable = true;
        # catppuccin needs real colors; "screen" (the default) has no truecolor
        terminal = "tmux-256color";
        extraConfig = ''
          set -ag terminal-overrides ",xterm-kitty:RGB,xterm-256color:RGB"
        '';

        # mkAfter: continuum hooks its autosave into status-right, so it must load
        # after catppuccin (which rewrites status-right) or autosave silently stops
        plugins = lib.mkAfter (
          with pkgs.tmuxPlugins;
          [
            {
              plugin = resurrect;
              extraConfig = ''
                set -g @resurrect-capture-pane-contents 'on'
              '';
            }
            {
              plugin = continuum;
              extraConfig = ''
                set -g @continuum-restore 'on'
                set -g @continuum-save-interval '10'
              '';
            }
          ]
        );
      };

      catppuccin.tmux.enable = true;
    };
}
