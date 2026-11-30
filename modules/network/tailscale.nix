{ lib, ... }:
{
  flake.modules.nixos.tailscale = {
    services.tailscale = {
      enable = true;
      openFirewall = true;
      useRoutingFeatures = lib.mkDefault "client";
      # lets lena drive tailscaled without sudo (systray, `tailscale up/set`)
      extraSetFlags = [ "--operator=lena" ];
    };
  };

  flake.modules.darwin.tailscale = {
    services.tailscale.enable = true;
  };
}
