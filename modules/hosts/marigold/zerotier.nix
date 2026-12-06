{
  flake.modules.nixos.marigold =
    { pkgs, ... }:
    {
      services.openssh.settings.AllowTcpForwarding = true;

      services.zerotierone = {
        enable = true;
        joinNetworks = [ "ebe7fbd445547591" ];
      };

      # port 80 forwarder, moved here from the old marigold box (ran in a tmux session there)
      systemd.services.zt-port80-forward = {
        description = "Forward port 80 to 192.168.193.29:8000 over ZeroTier";
        after = [
          "network-online.target"
          "zerotier-one.service"
        ];
        wants = [ "network-online.target" ];
        wantedBy = [ "multi-user.target" ];

        serviceConfig = {
          ExecStart = "${pkgs.socat}/bin/socat tcp-l:80,fork,reuseaddr tcp:192.168.193.29:8000";
          Restart = "always";
          RestartSec = "5s";
        };
      };
    };
}
