# Click-through crosshair overlay for Wayland (wlr-layer-shell; focus filtering via niri).
# Source: crosshair.py next to this file (originally ~/Projects/crosshair).
{
  lib,
  stdenvNoCC,
  python3,
  wrapGAppsHook4,
  gobject-introspection,
  gtk4,
  gtk4-layer-shell,
  glib,
  gdk-pixbuf,
  librsvg,
  webp-pixbuf-loader,
}:
let
  pythonEnv = python3.withPackages (ps: [
    ps.pygobject3
    ps.pycairo
    ps.evdev # --hold-right-click / --not-hold-right-click
  ]);

  # GTK decodes PNG/JPEG/TIFF itself and hands everything else to gdk-pixbuf, which
  # only sees loaders listed in one cache file; build one covering SVG and WebP too.
  loaderDirs = map (p: "${p}/lib/gdk-pixbuf-2.0/2.10.0/loaders") [
    gdk-pixbuf
    librsvg
    webp-pixbuf-loader
  ];
in
stdenvNoCC.mkDerivation {
  pname = "crosshair";
  version = "0.1.0";

  src = ./crosshair.py;
  dontUnpack = true;

  nativeBuildInputs = [
    wrapGAppsHook4
    gobject-introspection
    gdk-pixbuf.dev # gdk-pixbuf-query-loaders
  ];

  buildInputs = [
    pythonEnv
    gtk4
    gtk4-layer-shell
    glib
    gdk-pixbuf
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 $src $out/bin/crosshair
    substituteInPlace $out/bin/crosshair --replace-fail '#!/usr/bin/env python3' '#!${pythonEnv.interpreter}'

    mkdir -p $out/lib/crosshair
    gdk-pixbuf-query-loaders ${lib.concatMapStringsSep " " (d: "${d}/*.so") loaderDirs} \
      > $out/lib/crosshair/loaders.cache
    runHook postInstall
  '';

  preFixup = ''
    gappsWrapperArgs+=(
      # gtk4-layer-shell must load before libwayland-client; from Python that means preloading it
      --prefix LD_PRELOAD : ${gtk4-layer-shell}/lib/libgtk4-layer-shell.so
      --set GDK_PIXBUF_MODULE_FILE $out/lib/crosshair/loaders.cache
    )
  '';

  meta = {
    description = "Click-through crosshair overlay for Wayland compositors";
    mainProgram = "crosshair";
    platforms = lib.platforms.linux;
  };
}
