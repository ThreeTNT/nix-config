{
  flake.modules.nixos.lena-user = { pkgs, config, ... }: {
    sops.secrets."lena-passwd".neededForUsers = true;

    users.users.lena = {
      isNormalUser = true;
      group = "wheel";
      shell = pkgs.fish;
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICw7CHZkiNoG7StuF3NBnCHRWvsujJdX4ZTDIhz6YonH" # Lena
      ];
      hashedPasswordFile = config.sops.secrets."lena-passwd".path;
      home = "/home/lena";
    };

    home-manager.users.lena = {
      xdg.userDirs = {
        createDirectories = true;
      };

      home.stateVersion = "26.11";
    };
  };
}
