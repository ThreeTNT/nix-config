{ lib, ... }:
{
  flake.modules.nixos.tailscale = {
    services.tailscale = {
      enable = true;
      openFirewall = true;
      useRoutingFeatures = lib.mkDefault "client";
    };
  };

  flake.modules.darwin.tailscale = {
    services.tailscale.enable = true;
  };
}
