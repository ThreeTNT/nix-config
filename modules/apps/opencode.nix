{ inputs, ... }:
{
  flake.modules.homeManager.opencode =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      link = path: config.lib.file.mkOutOfStoreSymlink "${config.my.dots}/opencode/${path}";

      dirsIn = dir: lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir dir));

      # every skill in github:anthropics/skills, updated with the lockfile
      upstreamSkills = lib.listToAttrs (
        map (name: {
          name = "opencode/skills/${name}";
          value.source = "${inputs.anthropic-skills}/skills/${name}";
        }) (dirsIn "${inputs.anthropic-skills}/skills")
      );

      # your own skills: dots/opencode/skills/<name> (needs a rebuild to link new ones)
      ownSkillsDir = ../../dots/opencode/skills;
      ownSkills = lib.optionalAttrs (builtins.pathExists ownSkillsDir) (
        lib.listToAttrs (
          map (name: {
            name = "opencode/skills/${name}";
            value.source = link "skills/${name}";
          }) (dirsIn ownSkillsDir)
        )
      );
    in
    {
      # From nixpkgs (prebuilt in the binary cache) rather than upstream's flake, whose
      # node_modules hash broke the whole rebuild (Nov 2026). Lags upstream a little.
      home.packages = [ pkgs.opencode ];

      # Only config is linked; opencode's own state (cli.json, plugin state, plans/,
      # service-prod.json) stays a plain file in ~/.config/opencode.
      xdg.configFile = {
        "opencode/opencode.jsonc".source = link "opencode.jsonc";
        "opencode/plugins".source = link "plugins";
      }
      // upstreamSkills
      // ownSkills;
    };
}
