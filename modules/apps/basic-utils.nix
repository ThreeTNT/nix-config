let
  common =
    pkgs: with pkgs; [
      # editors
      helix
      vim

      # convenient globally available LSPs
      nixd
      nixfmt
      nixfmt-tree
      ty

      # secrets
      sops
      age
      ssh-to-age

      # archiving
      zip
      unzip
      xz

      # file utilities
      ripgrep
      jq
      file
      eza
      libheif

      # system monitoring
      btop
      fastfetch

      # networking
      nmap
      netcat
      socat
      bind.dnsutils # dig
      doggo
    ];
in
{
  flake.modules.nixos.basic-utils = { pkgs, ... }: {
    environment.systemPackages =
      common pkgs
      ++ (with pkgs; [
        pciutils
        usbutils
        ethtool
        appimage-run
      ]);
  };

  flake.modules.darwin.basic-utils = { pkgs, ... }: {
    environment.systemPackages =
      common pkgs
      ++ (with pkgs; [
        # empty for now
      ]);
  };
}
