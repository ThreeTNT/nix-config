# The agent user: the automation/ops account (bash, not fish), on marigold and the
# offsite-pollers.
{
  flake.modules.nixos.agent-user =
    { pkgs, ... }:
    {
      users.users.agent = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        shell = pkgs.bash;
        # user services keep running without a login session (loginctl enable-linger)
        linger = true;
        openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICw7CHZkiNoG7StuF3NBnCHRWvsujJdX4ZTDIhz6YonH" # Me (dev box)
        ];
        packages = with pkgs; [
          # essentials
          git
          curl
          wget
          jq
          unzip
          htop
          # networking tooling
          wireguard-tools
          dnsutils # dig
          inetutils # traceroute, etc.
          openssl
          # scripting
          python3
        ];
      };
    };
}
