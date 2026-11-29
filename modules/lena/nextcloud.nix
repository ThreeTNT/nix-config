{
  # mounts nextcloud.estrogenuinely.ca at ~/Nextcloud over WebDAV (rclone), on login
  flake.modules.homeManager.nextcloud =
    { config, ... }:
    {
      sops.secrets = {
        nextcloud-mount-username.sopsFile = ./secrets/general.yaml;
        nextcloud-mount-password.sopsFile = ./secrets/general.yaml;
      };

      # the WebDAV URL contains the username, so render it at runtime too
      sops.templates.nextcloud-url.content = "https://nextcloud.estrogenuinely.ca/remote.php/dav/files/${config.sops.placeholder.nextcloud-mount-username}/";

      # rclone-config.service picks up sops-nix.service as a dependency on its own
      programs.rclone = {
        enable = true;
        remotes.nextcloud = {
          config = {
            type = "webdav";
            vendor = "nextcloud";
          };
          secrets = {
            url = config.sops.templates.nextcloud-url.path;
            user = config.sops.secrets.nextcloud-mount-username.path;
            pass = config.sops.secrets.nextcloud-mount-password.path;
          };
          mounts."/" = {
            enable = true;
            mountPoint = "${config.home.homeDirectory}/Nextcloud";
            options.dir-cache-time = "5m";
          };
        };
      };
    };
}
