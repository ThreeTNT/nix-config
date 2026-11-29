{
  flake.modules.homeManager.fastfetch =
    { pkgs, lib, config, ... }:
    let
      pictures = config.xdg.userDirs.pictures;
      logoDir = "${pictures}/fetch-logos";

      ff = pkgs.writeShellScriptBin "ff" ''
        img=$(${pkgs.findutils}/bin/find "${logoDir}" \
          -maxdepth 1 \
          -type f \
          -name '*.png' \
          | ${pkgs.coreutils}/bin/shuf -n1)
        exec ${pkgs.fastfetch}/bin/fastfetch ''${img:+--logo "$img"} "$@"
      '';
    in
    {
      home.packages = [ ff ];

      programs.fastfetch = {
        enable = true;

        settings = {
          logo = {
            source = "${logoDir}/default.png";
            padding = {
              top = 2;
              left = 2;
              right = 3;
            };
          }
          // (
            if pkgs.stdenv.hostPlatform.isDarwin then
              {
                # fastfetch on macOS is built without ImageMagick, so "auto" can't decode/resize the png.
                # kitty-direct hands the file to kitty to scale; with only a width (c=) kitty keeps the
                # aspect ratio, while no size at all means native resolution (huge)
                type = "kitty-direct";
                width = 36;
              }
            else
              {
                height = 18;
                preserveAspectRatio = true;
              }
          );

          display = {
            separator = " ➜ ";
            color = {
              keys = "#F5A9BB";
              title = "#5BCEFA";
              separator = "#F0F0F0";
            };
            key.paddingLeft = 3;
          };

          modules = [
            { type = "title"; }
            {
              type = "custom";
              format = "┌──────────────── system ────────────────┐";
              outputColor = "#5BCEFA";
            }
            "os"
            "kernel"
            "uptime"
            "packages"
            "shell"
            {
              type = "custom";
              format = "├──────────────── desktop ───────────────┤";
              outputColor = "#F5A9BB";
            }
            "wm"
            "terminal"
            "terminalfont"
            {
              type = "custom";
              format = "├─────────────── hardware ───────────────┤";
              outputColor = "#F0F0F0";
            }
            "cpu"
            "gpu"
            "memory"
            "disk"
            {
              type = "custom";
              format = "├──────────────── network ───────────────┤";
              outputColor = "#F5A9BB";
            }
            "localip"
            {
              type = "command";
              key = "Tailscale";
              text = "tailscale ip -4";
            }
            {
              type = "custom";
              format = "└────────────────────────────────────────┘";
              outputColor = "#5BCEFA";
            }
            "break"
            "colors"
          ];
        };
      };
    };
}
