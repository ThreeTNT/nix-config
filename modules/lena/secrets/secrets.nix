{ inputs, ... }:
{
  # lena's user-level secrets, decrypted by home-manager's sops into ~/.config/sops-nix
  flake.modules.homeManager.lena-secrets = {
    imports = [ inputs.sops-nix.homeManagerModules.sops ];

    sops = {
      age.sshKeyPaths = [ "/var/lib/lena_id_ed25519" ];

      secrets = {
        weak-password.sopsFile = ./general.yaml;
        strong-password.sopsFile = ./general.yaml;
        email.sopsFile = ./general.yaml;
        bw-url.sopsFile = ./general.yaml;
        kiro-gateway-api-key.sopsFile = ./general.yaml;
      };
    };
  };
}
