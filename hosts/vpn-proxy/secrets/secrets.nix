# vpn-proxy secrets: PIA account + the forwarder's proxy auth.
# pia.yaml is encrypted to THIS host's ssh-derived age key (see
# .sops.yaml) — decrypt at activation via the host ssh key (fleet
# pattern, same as minipc-1). Edit ON the host: `pia-secrets-edit`.
{ ... }:
{
  sops = {
    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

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
}
