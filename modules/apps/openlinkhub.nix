let
  # it parses `nvidia-smi --query-gpu=temperature.gpu` as an integer, but newer drivers
  # print "52.62", so the GPU temperature always read 0
  openlinkhub =
    pkgs:
    pkgs.openlinkhub.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./openlinkhub-fractional-gpu-temp.patch ];
    });
in
{
  # OpenLinkHub: control for Corsair (iCUE) devices, web UI on http://127.0.0.1:27003.
  # System half: the package and device access. User half (below): the service.
  flake.modules.nixos.openlinkhub = { pkgs, ... }: {
    environment.systemPackages = [ (openlinkhub pkgs) ];

    # OpenLinkHub opens the devices' hidraw nodes, which sit *under* the USB device,
    # hence SUBSYSTEMS (any parent) rather than SUBSYSTEM. uaccess gives them to whoever
    # is logged in at the seat; it only works from a rules file ordered before
    # 73-seat-late, so this can't go in services.udev.extraRules (99-local.rules).
    services.udev.packages = [
      (pkgs.writeTextDir "lib/udev/rules.d/70-openlinkhub.rules" ''
        # Corsair, vendor 1b1c
        SUBSYSTEMS=="usb", ATTRS{idVendor}=="1b1c", TAG+="uaccess"
      '')
    ];
  };

  # Runs in the user's graphical session: device access comes from uaccess (the seat
  # user), and it uses the session bus (MPRIS) and Wayland.
  flake.modules.homeManager.openlinkhub =
    { pkgs, ... }:
    let
      pkg = openlinkhub pkgs;
      app = "${pkg}/opt/OpenLinkHub";

      # OpenLinkHub runs from a writable directory holding its config, database and
      # web assets. Keep the web assets in step with the binary on every start; the
      # database only gains new default files (existing ones are user state).
      start = pkgs.writeShellScript "openlinkhub-start" ''
        set -eu
        dir="$HOME/.local/share/openlinkhub"
        mkdir -p "$dir"
        cd "$dir"
        for d in static web; do
          rm -rf "$d"
          cp -r --no-preserve=mode,ownership ${app}/$d "$d"
        done
        mkdir -p database
        cp -rn --no-preserve=mode,ownership ${app}/database/. database/
        exec ${pkg}/bin/OpenLinkHub .
      '';
    in
    {
      systemd.user.services.openlinkhub = {
        Unit = {
          Description = "OpenLinkHub (Corsair iCUE device control)";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          ExecStart = "${start}";
          # user services get a minimal PATH; GPU temperatures come from nvidia-smi
          Environment = [ "PATH=/run/current-system/sw/bin" ];
          Restart = "on-failure";
          RestartSec = 5;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
}
