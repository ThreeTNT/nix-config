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

  # user-level tools (formerly lena/basic-linux.nix, minus the GUI bits now in gui-utils)
  flake.modules.homeManager.basic-utils = { lib, pkgs, ... }: {
    home.packages =
      with pkgs;
      [
        bash
        libheif
        tmux
        delta
      ]
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        ddcutil
        kiro-cli
      ];
  };
}
