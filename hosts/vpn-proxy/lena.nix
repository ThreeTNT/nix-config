# vpn-proxy's lena: plain admin user, no sops/home-manager extras (headless
# forwarder host; secrets arrive with the PIA step).
{ ... }:
{
  users.users.lena = {
    isNormalUser = true;
    group = "wheel";
    home = "/home/lena";
  };
}
