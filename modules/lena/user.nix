{
  # lena's account. A host that wants a password for lena defines the sops secret
  # "lena-passwd" (with neededForUsers = true); without it the account is key-only.
  flake.modules.nixos.lena-user =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    {
      users.users.lena = {
        isNormalUser = true;
        group = "wheel";
        shell = pkgs.fish;
        openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICw7CHZkiNoG7StuF3NBnCHRWvsujJdX4ZTDIhz6YonH" # Lena
        ];
        hashedPasswordFile = lib.mkIf (
          config.sops.secrets ? "lena-passwd"
        ) config.sops.secrets."lena-passwd".path;
        home = "/home/lena";
      };

      # the shell has to be enabled system-wide too
      programs.fish.enable = true;
    };

  flake.modules.darwin.lena-user = { pkgs, ... }: {
    users.users.lena = {
      home = "/Users/lena";
      shell = pkgs.fish;
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICw7CHZkiNoG7StuF3NBnCHRWvsujJdX4ZTDIhz6YonH" # Lena
      ];
    };

    programs.fish.enable = true;
    environment.shells = [ pkgs.fish ];
  };
}
