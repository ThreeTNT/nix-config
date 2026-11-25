{ inputs, ... }:
{
  flake.modules.homeManager.dms-niri =
    { config, pkgs, ... }:
    let
      # At build time it sed-patches one line in the WorkspaceSwitcher QML to filter out any
      # workspace named "scratch".
      dmsShellNoScratchWs =
        inputs.dms.packages.${pkgs.stdenv.hostPlatform.system}.dms-shell.overrideAttrs
          (old: {
            postInstall = (old.postInstall or "") + ''
              chmod -R u+w $out/share/quickshell/dms
              sed -i 's|workspaces = workspaces.slice().sort((a, b) => a.idx - b.idx);|workspaces = workspaces.slice().sort((a, b) => a.idx - b.idx).filter(ws => ws.name !== "scratch");|' \
                $out/share/quickshell/dms/Modules/DankBar/Widgets/WorkspaceSwitcher.qml
            '';
          });

      link = path: config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/${path}";
    in
    {
      programs.dank-material-shell = {
        enable = true;
        package = dmsShellNoScratchWs;
      };

      xdg.configFile = {
        "DankMaterialShell/settings.json".source = link "settings.json";

        "niri/dms/binds.kdl".source = link "niri/binds.kdl";
        "niri/dms/layout.kdl".source = link "niri/layout.kdl";
        "niri/dms/outputs.kdl".source = link "niri/outputs.kdl";
        "niri/dms/cursor.kdl".source = link "niri/cursor.kdl";
        "niri/dms/windowrules.kdl".source = link "niri/windowrules.kdl";
        "niri/dms/alttab.kdl".source = link "niri/alttab.kdl";
      };
    };
}
