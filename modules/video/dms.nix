{ inputs, ... }:
{
  flake.modules.homeManager.dms-niri =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # At build time it sed-patches one line in the WorkspaceSwitcher QML to filter out any
      # workspace named "scratch" (used by nscratch). The sed no-ops if the line changes
      # upstream - the patch just stops applying instead of breaking the build.
      #
      # Keep Awake (the bar/control center toggle) is patched to only hold off suspend: the
      # screen still turns off and the session still locks on the normal idle timeouts.
      # Upstream it stops all three, once in IdleService's timers and once through a Wayland
      # idle inhibitor on the bar. Apps that inhibit idle themselves (video players) still
      # keep the screen on. In IdleService the local suspendTimeout shadows the property, so
      # one replacement covers all three timers. If a line changes upstream the build prints a
      # warning and Keep Awake goes back to keeping the screen on and unlocked.
      dmsShellPatched =
        inputs.dms.packages.${pkgs.stdenv.hostPlatform.system}.dms-shell.overrideAttrs
          (old: {
            postInstall = (old.postInstall or "") + ''
              chmod -R u+w $out/share/quickshell/dms
              sed -i 's|workspaces = workspaces.slice().sort((a, b) => a.idx - b.idx);|workspaces = workspaces.slice().sort((a, b) => a.idx - b.idx).filter(ws => ws.name !== "scratch");|' \
                $out/share/quickshell/dms/Modules/DankBar/Widgets/WorkspaceSwitcher.qml

              substituteInPlace $out/share/quickshell/dms/Services/IdleService.qml \
                --replace-warn \
                  'const base = enabled && !SessionService.idleInhibited && !externalInhibitActive;' \
                  'const suspendTimeout = SessionService.idleInhibited ? 0 : root.suspendTimeout; const base = enabled && !externalInhibitActive;'
              substituteInPlace $out/share/quickshell/dms/Modules/DBar/DBarWindow.qml \
                --replace-warn \
                  'enabled: SessionService.idleInhibited || IdleService.externalInhibitActive' \
                  'enabled: IdleService.externalInhibitActive'
            '';
          });

      # The bar background (Qt Quick Shapes / CurveRenderer) does not survive a
      # "Graphics device lost" event (NVIDIA EGL context loss) - quickshell keeps
      # running with a fully transparent bar until restarted. Watch the journal and
      # bounce dms when that happens.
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

      link = path: config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/${path}";

      # Plugins dms-plugin-registry dropped (Nov 2026), built the way the registry
      # built them, pinned to the revision it last shipped.
      pinnedPlugin =
        {
          id,
          version,
          url,
          rev,
          hash,
          path ? null,
        }:
        pkgs.stdenvNoCC.mkDerivation {
          pname = "dms-plugin-${id}";
          inherit version;
          src = pkgs.fetchgit {
            inherit url rev hash;
            fetchSubmodules = false;
          };
          preferLocalBuild = true;
          allowSubstitutes = false;
          dontConfigure = true;
          dontBuild = true;
          installPhase = ''
            mkdir -p $out
            cp -r ./${if path == null then "./" else path}/* $out
          '';
        };
    in
    {
      imports = [
        inputs.dms.homeModules.dank-material-shell
        # registry of plugin definitions for programs.dank-material-shell.plugins
        inputs.dms-plugin-registry.nixosModules.default
      ];

      programs.dank-material-shell = {
        enable = true;
        package = dmsShellPatched;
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
          dankBatteryAlerts = {
            enable = true;
            src = pinnedPlugin {
              id = "dankBatteryAlerts";
              version = "1.1.2";
              url = "https://github.com/AvengeMedia/dms-plugins";
              rev = "f4583449f12920e0a2f16808b00a860c27f0173d";
              hash = "sha256-QkQPqP7Wmo5DLRyKNSY5NuOau4LSaSfz3DYdHDLxluA=";
              path = "DankBatteryAlerts";
            };
          };
          dockerManager.enable = true;

          mediaPlayer = {
            enable = true;
            settings = {
              preferredSource = "spotify";
            };
          };
        };
      };

      systemd.user.services.dms-bar-recovery = {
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

      # DMS owns settings.json and rewrites it from its settings UI; linking it into
      # dots makes those edits show up as git diffs. (The old activation script that
      # jq-merged idle/clock keys into it is gone: those values now live in the
      # tracked file, and its `mv` would have replaced the symlink.)
      xdg.configFile."DankMaterialShell/settings.json".source = link "DankMaterialShell/settings.json";
    };

  # DMS greeter via greetd, replacing SDDM + autologin.
  flake.modules.nixos.dms-greeter = { config, ... }: {
    services.greetd.enable = true;

    services.displayManager.dms-greeter = {
      enable = true;
      compositor.name = "niri";
      # Copy lena's DMS settings/session/colors so the greeter looks like the desktop
      configHome = "/home/lena";
    };

    # The greeter is spawned by greetd (a system service), not a login shell,
    # so it never picks up NixOS's XDG_DATA_DIRS. Without this the greeter
    # finds no sessions to offer and no system icon themes.
    systemd.services.greetd.environment.XDG_DATA_DIRS =
      "${config.services.displayManager.sessionData.desktops}/share:/run/current-system/sw/share";
  };
}
