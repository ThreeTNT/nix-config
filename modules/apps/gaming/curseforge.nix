{
  # TODO: add netrc support to become truly declarative

  flake.modules.homeManager.curseforge =
    { pkgs, ... }:
    let
      pname = "curseforge";
      # the AppImage's embedded X-AppImage-Version; keep in sync with the hash below
      version = "1.326.0-42377.42377";

      # upstream only publishes an unversioned "latest" URL, so the hash is what
      # pins the build — a CurseForge update breaks this until both are bumped
      src = pkgs.fetchurl {
        url = "https://curseforge.overwolf.com/downloads/curseforge-latest-linux.AppImage";
        hash = "sha256-hy0GpwDqKi3ujEdA1aBRA/DBbHyWn1jMoiw2TErBAjo=";
      };

      # the AppImage's squashfs contents, as a store path
      extracted = pkgs.appimageTools.extract { inherit pname version src; };

      # the launcher itself
      curseforge = pkgs.appimageTools.wrapType2 { inherit pname version src; };

      # just the icons, installed where icon themes look for them
      curseforge-icons = pkgs.stdenv.mkDerivation {
        pname = "${pname}-icons";
        inherit version;
        dontUnpack = true;

        installPhase = ''
          runHook preInstall

          found=0
          while IFS= read -r f; do
            size=$(basename "$(dirname "$(dirname "$f")")") # e.g. 512x512
            install -Dm444 "$f" "$out/share/icons/hicolor/$size/apps/curseforge.png"
            found=1
          done < <(find ${extracted} -path '*/icons/hicolor/*/apps/*.png')

          if [ "$found" = 0 ]; then
            echo "no hicolor icons found; PNGs present:" >&2
            find ${extracted} -name '*.png' >&2
            exit 1
          fi

          runHook postInstall
        '';
      };
    in
    {
      home.packages = [
        curseforge
        curseforge-icons
      ];

      xdg.desktopEntries.curseforge = {
        name = "CurseForge";
        comment = "Minecraft launcher for mods";
        exec = "${curseforge}/bin/curseforge --no-sandbox %u";
        icon = "curseforge";
        terminal = false;
        categories = [ "Game" ];
        settings.StartupWMClass = "CurseForge";
        mimeType = [
          "x-scheme-handler/curseforge"
          "x-scheme-handler/cfauth"
          "x-scheme-handler/curseforge-checkout"
        ];
      };

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "x-scheme-handler/curseforge" = "curseforge.desktop";
          "x-scheme-handler/cfauth" = "curseforge.desktop";
          "x-scheme-handler/curseforge-checkout" = "curseforge.desktop";
        };
      };
    };
}
