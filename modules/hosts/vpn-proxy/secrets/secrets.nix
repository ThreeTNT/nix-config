# vpn-proxy secrets: PIA account + the forwarder's proxy auth.
# pia.yaml is encrypted to THIS host's ssh-derived age key (see
# .sops.yaml) — decrypted at activation via the host ssh key (fleet
# pattern, same as marigold). Edit ON the host: `pia-secrets-edit`.
{
  flake.modules.nixos.vpn-proxy =
    { ... }:
    {
      sops = {

        secrets = {
          "pia/username" = {
            sopsFile = ./pia.yaml;
          };
          "pia/password" = {
            sopsFile = ./pia.yaml;
          };
          "pia/proxy-user" = {
            sopsFile = ./pia.yaml;
          };
          "pia/proxy-pass" = {
            sopsFile = ./pia.yaml;
          };
        };
      };
    };
}
