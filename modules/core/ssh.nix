{ lib, ... }:
{
  flake.modules.nixos.ssh = {
    services.openssh = {
      enable = true;
      settings = {
        PermitRootLogin = lib.mkDefault "no";
      };
    };
  };

  flake.modules.darwin.ssh = {
    services.openssh.enable = true;
  };

  flake.modules.homeManager.ssh = { config, lib, ... }: {
    # One-time migration: a real ~/.ssh directory (keys, known_hosts, ...) would be
    # moved aside to ~/.ssh.hm-backup by home-manager when ~/.ssh becomes a symlink.
    # Move its contents into ~/.config/ssh first instead, refusing on any name clash.
    home.activation.migrateDotSsh = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
      if [[ -d "$HOME/.ssh" && ! -L "$HOME/.ssh" ]]; then
        dest="${config.xdg.configHome}/ssh"
        run mkdir -p "$dest"
        # the old home-manager-managed config link; the new one comes from dots
        if [[ -L "$HOME/.ssh/config" ]]; then
          run rm "$HOME/.ssh/config"
        fi
        shopt -s dotglob nullglob
        for f in "$HOME/.ssh"/*; do
          name="''${f##*/}"
          if [[ -e "$dest/$name" || -L "$dest/$name" ]]; then
            echo "migrateDotSsh: $dest/$name already exists; move ~/.ssh/$name by hand" >&2
            exit 1
          fi
        done
        for f in "$HOME/.ssh"/*; do
          run mv "$f" "$dest/"
        done
        shopt -u dotglob nullglob
        run rmdir "$HOME/.ssh"
      fi
    '';

    # ~/.ssh points at ~/.config/ssh, whose config comes from dots; programs.ssh is
    # left off because it would write a second ~/.ssh/config into the same place
    home.file.".ssh".source = config.lib.file.mkOutOfStoreSymlink "${config.xdg.configHome}/ssh";

    xdg.configFile."ssh/config".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/ssh/config";
    # run by `Match exec` in ssh/config to point ~/.ssh-agent at bitwarden's or rbw's agent
    xdg.configFile."ssh/ssh-agent-select".source =
      config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/ssh/ssh-agent-select";
  };
}
