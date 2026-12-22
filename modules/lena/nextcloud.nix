{
  # mounts nextcloud.estrogenuinely.ca at ~/Nextcloud over WebDAV (rclone), on login.
  # Linux mounts through FUSE; macOS uses `rclone nfsmount` (rclone serves NFS on
  # localhost and the built-in NFS client mounts it), so no macFUSE/FUSE-T needed.
  flake.modules.homeManager.nextcloud =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
      rclone = lib.getExe config.programs.rclone.package;

      urlFile = config.sops.templates.nextcloud-url.path;
      userFile = config.sops.secrets.nextcloud-mount-username.path;
      passFile = config.sops.secrets.nextcloud-mount-password.path;
      obscuredPassFile = "${config.xdg.configHome}/rclone/nextcloud-pass.obscured";

      # rclone wants `pass` obscured, and `config update` only obscures values that
      # don't already look obscured. The app password happens to look obscured, so it
      # got stored raw and decoded into garbage (401). So obscure it ourselves first:
      # an already-obscured value is stored as is.
      obscurePass = pkgs.writeShellScript "rclone-nextcloud-pass" ''
        set -eu
        umask 077
        mkdir -p "$(dirname ${obscuredPassFile})"
        ${rclone} obscure - < ${passFile} > ${obscuredPassFile}
      '';
    in
    {
      sops.secrets = {
        nextcloud-mount-username.sopsFile = ./secrets/general.yaml;
        nextcloud-mount-password.sopsFile = ./secrets/general.yaml;
      };

      # the WebDAV URL contains the username, so render it at runtime too
      sops.templates.nextcloud-url.content = "https://nextcloud.estrogenuinely.ca/remote.php/dav/files/${config.sops.placeholder.nextcloud-mount-username}/";

      # on Linux, rclone-config.service picks up sops-nix.service as a dependency on its own
      programs.rclone = {
        enable = true;
        remotes.nextcloud = {
          config = {
            type = "webdav";
            vendor = "nextcloud";
          };
          secrets = {
            url = urlFile;
            user = userFile;
            pass = obscuredPassFile;
          };
          mounts."/" = {
            enable = true;
            mountPoint = "${config.home.homeDirectory}/Nextcloud";
            mountType = if isDarwin then "nfsmount" else "mount";
            # WebDAV has no change notifications, so changes made elsewhere only show up
            # once the cached listing expires. Re-listing is lazy (only folders you look at).
            options.dir-cache-time = "30s";
          };
        };
      };

      systemd.user.services.rclone-config.Service.ExecStartPre = lib.mkIf isLinux "${obscurePass}";

      # launchd has no ordering: the sops-nix agent (which decrypts into a temp dir
      # that's wiped on reboot) and rclone-config both start at login. So wait for the
      # secrets, obscure the password, then run home-manager's config script (which
      # is also its systemd ExecStart, unused on darwin). The mount waits for
      # rclone.conf, which only appears once complete.
      launchd.agents.rclone-config.config.ProgramArguments = lib.mkIf isDarwin (
        lib.mkForce [
          "${pkgs.writeShellScript "rclone-config-nextcloud" ''
            set -eu
            for i in $(seq 120); do
              [ -s ${urlFile} ] && [ -s ${userFile} ] && [ -s ${passFile} ] && break
              sleep 1
            done
            ${obscurePass}
            exec ${lib.head config.systemd.user.services.rclone-config.Service.ExecStart}
          ''}"
        ]
      );
    };
}
