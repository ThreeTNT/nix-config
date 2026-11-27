{
  # Game streaming (Moonlight). A second, greeter-scoped Sunshine instance runs inside
  # the DMS greeter too, so the login screen can be streamed and remote logins work
  # without autologin.
  flake.modules.nixos.celosia =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Same settings as the user-session instance (port + allowed web UI origins),
      # derived from services.sunshine.settings so they stay in sync.
      sunshineGreeterConf = pkgs.writeText "sunshine-greeter.conf" (
        lib.concatStringsSep "\n" (
          lib.mapAttrsToList (k: v: "${k}=${toString v}") config.services.sunshine.settings
        )
        + "\n"
      );
    in
    {
      services.sunshine = {
        enable = true;
        autoStart = true;
        capSysAdmin = true;
        openFirewall = true;

        settings = {
          csrf_allowed_origins = "https://10.0.10.42:47990,https://100.120.33.77:47990,https://celosia:47990";
        };
      };

      # dms-greeter includes /etc/greetd/niri_overrides.kdl in the greeter's niri
      # config - use it to spawn a greeter-scoped Sunshine instance. It captures via
      # wlr-screencopy + NVENC (same backend as the user session, no root/caps needed)
      # and injects input through uinput (the active seat session gets /dev/uinput
      # access via logind's ACL). The user-session instance takes over after login;
      # both share the same cert/pairing so Moonlight only ever sees one host.
      environment.etc."greetd/niri_overrides.kdl".source = pkgs.writeText "niri_overrides.kdl" ''
        spawn-at-startup "${config.services.sunshine.package}/bin/sunshine" "${sunshineGreeterConf}"
      '';

      # Share Sunshine's server cert + pairing state with the greeter user
      # (fresh copy at boot; new Moonlight pairings done from the desktop session
      # are picked up after the next reboot).
      systemd.services.sunshine-greeter-credentials = {
        description = "Share Sunshine credentials with the DMS greeter";
        wantedBy = [ "multi-user.target" ];
        before = [ "greetd.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          SRC="/home/lena/.config/sunshine"
          DST="/var/lib/dms-greeter/.config/sunshine"
          mkdir -p "$DST/credentials"
          if [ -f "$SRC/credentials/cacert.pem" ] && [ -f "$SRC/credentials/cakey.pem" ]; then
            cp -f "$SRC/credentials/cacert.pem" "$SRC/credentials/cakey.pem" "$DST/credentials/"
          fi
          if [ -f "$SRC/sunshine_state.json" ]; then
            cp -f "$SRC/sunshine_state.json" "$DST/sunshine_state.json"
          fi
          chown -R dms-greeter:dms-greeter "$DST" 2>/dev/null || true
        '';
      };
    };
}
