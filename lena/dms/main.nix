{ lib, pkgs, flake-inputs, ... }:
let
  # Hide the niri "scratch" workspace (used by nscratch) from the bar's
  # workspace switcher. DMS/niri have no built-in way to hide a named
  # workspace, so patch the widget's niri list at package build time.
  # The sed no-ops (exit 0) if the line changes in a future DMS update -
  # the patch just stops applying instead of breaking the build.
  dmsShellNoScratchWs =
    flake-inputs.dms.packages.${pkgs.stdenv.hostPlatform.system}.dms-shell.overrideAttrs
      (old: {
        postInstall = (old.postInstall or "") + ''
          # QML files are copied from the store read-only; make writable before sed
          chmod -R u+w $out/share/quickshell/dms
          sed -i 's|workspaces = workspaces.slice().sort((a, b) => a.idx - b.idx);|workspaces = workspaces.slice().sort((a, b) => a.idx - b.idx).filter(ws => ws.name !== "scratch");|' \
            $out/share/quickshell/dms/Modules/DankBar/Widgets/WorkspaceSwitcher.qml
        '';
      });

  # The bar background (Qt Quick Shapes / CurveRenderer) does not survive
  # a "Graphics device lost" event (NVIDIA EGL context loss) - quickshell
  # keeps running with a fully transparent bar until it is restarted.
  # Watch the journal and bounce dms when that happens.
  # (Observed 2026-10-30 with quickshell 0.2.1 / Qt 6.11.2 / RTX 4090.)
  dmsBarRecoveryScript = pkgs.writeShellScript "dms-bar-recovery" ''
    export PATH="${lib.makeBinPath [ pkgs.systemd ]}"
    journalctl --user -u dms.service --follow --lines=0 --output=cat |
    while read -r line; do
      case "$line" in
        *"Graphics device lost"*)
          echo "dms-bar-recovery: graphics device lost detected, restarting dms.service"
          systemctl --user restart dms.service
          # ignore journal noise from the restart itself
          sleep 20
          ;;
      esac
    done
  '';
in
{
  home-manager.users.lena.programs.dank-material-shell = {
    enable = true;
    package = dmsShellNoScratchWs;
    systemd = {
      enable = true;
      restartIfChanged = true;
    };

    enableSystemMonitoring = true; # System monitoring widgets (dgop)
    enableVPN = true; # VPN management widget
    enableDynamicTheming = true; # Wallpaper-based theming (matugen)
    enableAudioWavelength = true; # Audio visualizer (cava)
    enableCalendarEvents = true; # Calendar integration (khal)
    enableClipboardPaste = true; # Pasting items from the clipboard (wtype)

    plugins = {
      dankBatteryAlerts.enable = true;
      dockerManager.enable = true;

      mediaPlayer = {
        enable = true;
        settings = {
          preferredSource = "spotify";
        };
      };
    };
  };

  home-manager.users.lena.systemd.user.services.dms-bar-recovery = {
    Unit = {
      Description = "Restart DMS when its graphics context is lost (fixes transparent bar)";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${dmsBarRecoveryScript}";
      Restart = "always";
      RestartSec = "10s";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Keep DMS's built-in settings in sync with what we want. DMS owns
  # settings.json, so merge only these keys instead of making the whole file
  # read-only via programs.dank-material-shell.settings.
  # - Idle policy (monitor off / lock / suspend, inhibitor-aware): timeouts are
  #   in seconds, matching DMS's Power & Sleep settings tab.
  # - notificationOverlayEnabled: put popups on the overlay layer-shell layer so
  #   niri shows them over fullscreen windows (niri's focused fullscreen windows
  #   cover the "top" layer; critical notifications already use overlay).
  # - use24HourClock: false for 12-hour AM/PM time (DMS defaults to 24-hour).
  #   Applies to the bar, lock screen, and the greetd greeter (which copies
  #   lena's DMS settings via configHome).
  home-manager.users.lena.home.activation.dmsSettingsMerge = ''
    CFG_DIR="$HOME/.config/DankMaterialShell"
    CFG="$CFG_DIR/settings.json"
    mkdir -p "$CFG_DIR"
    if [ -f "$CFG" ]; then
      tmp=$(mktemp)
      if ${pkgs.jq}/bin/jq \
        '.acMonitorTimeout = 600
        | .acLockTimeout = 900
        | .acSuspendTimeout = 3600
        | .lockBeforeSuspend = true
        | .batteryMonitorTimeout = 600
        | .batteryLockTimeout = 900
        | .batterySuspendTimeout = 3600
        | .notificationOverlayEnabled = true
        | .use24HourClock = false' "$CFG" > "$tmp"; then
        mv "$tmp" "$CFG"
      else
        rm -f "$tmp"
        echo "dmsSettingsMerge: failed to update $CFG" >&2
      fi
    else
      echo '{"acMonitorTimeout":600,"acLockTimeout":900,"acSuspendTimeout":3600,"lockBeforeSuspend":true,"batteryMonitorTimeout":600,"batteryLockTimeout":900,"batterySuspendTimeout":3600,"notificationOverlayEnabled":true,"use24HourClock":false}' > "$CFG"
    fi
  '';
}
