{
  # Rui's own admin account (key-only; wheel, so passwordless sudo where a host has it)
  flake.modules.nixos.rui-user = { pkgs, ... }: {
    users.users.rui = {
      isNormalUser = true;
      extraGroups = [ "wheel" ];
      shell = pkgs.fish;
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAq4XsRorOLo7URBB1krIzhJi/ODqjUtD345D/DUrEkH" # Rui
      ];
      packages = with pkgs; [
        bash
        git
      ];
    };

    # the shell has to be enabled system-wide too
    programs.fish.enable = true;
  };
}
