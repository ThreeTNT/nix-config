# The agent user: the automation/ops account for this host (bash, not fish).
# Used for the PIA bring-up, the forwarder, and the live-trading client later.
{
  flake.modules.nixos.vpn-proxy =
    { pkgs, ... }:
    {
      users.users.agent = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        shell = pkgs.bash;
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
          # networking / VPN tooling (PIA step: wireguard + port-forward scripts)
          wireguard-tools
          dnsutils # dig
          inetutils # traceroute, etc.
          openssl # PIA port-forward signature ops
          # scripting
          python3
        ];
      };
    };
}
