{
  # Click-through crosshair overlay (packages/crosshair). Needs a wlr-layer-shell
  # compositor; the focus filters need niri, the right-click modes need the `input` group.
  flake.modules.homeManager.crosshair =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.programs.crosshair;
      args = lib.cli.toCommandLineGNU { } cfg.settings ++ lib.optional cfg.tray.enable "--tray";

      settingsType =
        with lib.types;
        attrsOf (
          nullOr (oneOf [
            bool
            int
            float
            str
          ])
        );
      toml = pkgs.formats.toml { };
    in
    {
      options.programs.crosshair = {
        enable = lib.mkEnableOption "the crosshair overlay";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.callPackage ../../packages/crosshair/package.nix { };
          defaultText = lib.literalExpression "pkgs.callPackage ./packages/crosshair/package.nix { }";
          description = "The crosshair package.";
        };

        settings = lib.mkOption {
          type = settingsType;
          default = { };
          example = {
            style = "cross";
            size = 14;
            gap = 5;
            color = "#ff0044";
            hold-right-click = true;
          };
          description = ''
            Command-line options the overlay starts with, keyed by long option name
            without the leading dashes (see `crosshair --help`). `true` passes a bare
            flag; `false` and `null` omit the option. With no focus option the overlay
            only shows while Sober (`^org.vinegarhq.Sober$`) is focused; set
            `any-window = true` to always show. The active profile and changes made
            from the tray sit on top of these.
          '';
        };

        profiles = lib.mkOption {
          type = lib.types.attrsOf settingsType;
          default = { };
          example = {
            sniper = {
              style = "dot";
              size = 6;
              color = "#ff0044";
            };
            hip-fire = {
              style = "circle";
              size = 18;
              not-hold-right-click = true;
            };
          };
          description = ''
            Named profiles, switchable from the tray or with `crosshair --profile NAME`;
            same keys as {option}`settings`. Written to
            {file}`$XDG_CONFIG_HOME/crosshair/profiles.toml`, which the overlay reloads
            when it changes. A profile called `default` replaces the built-in one.
          '';
        };

        tray.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Show a tray icon (StatusNotifierItem): left click switches the overlay
            on/off, scrolling cycles profiles, the menu changes profile, visibility,
            style and colour.
          '';
        };

        service.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Run the overlay as a user service in the graphical session.";
        };
      };

      config = lib.mkIf cfg.enable {
        home.packages = [ cfg.package ];

        xdg.configFile."crosshair/profiles.toml" = lib.mkIf (cfg.profiles != { }) {
          source = toml.generate "crosshair-profiles.toml" {
            profiles = lib.mapAttrs (_: lib.filterAttrs (_: v: v != null)) cfg.profiles;
          };
        };

        systemd.user.services.crosshair = lib.mkIf cfg.service.enable {
          Unit = {
            Description = "Click-through crosshair overlay";
            After = [ "graphical-session.target" ];
            PartOf = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = lib.escapeShellArgs ([ (lib.getExe cfg.package) ] ++ args);
            Restart = "on-failure";
            RestartSec = 3;
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
      };
    };
}
