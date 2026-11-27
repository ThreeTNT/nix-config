{
  # rbw (CLI bitwarden). Its config.json is written at system activation from lena's
  # home-manager sops secrets, so this is a NixOS module rather than a home-manager one.
  flake.modules.nixos.lena-rbw =
    { pkgs, config, ... }:
    let
      hm = config.home-manager.users.lena;
      cfg_dir = hm.xdg.configHome;
      email-path = hm.sops.secrets.email.path;
      bw-url-path = hm.sops.secrets.bw-url.path;
    in
    {
      home-manager.users.lena.home.packages = with pkgs; [
        rbw
        pinentry-tty
      ];

      system.activationScripts.rbw-setup = {
        deps = [ "setupSecrets" ];
        text = ''
          mkdir -p ${cfg_dir}/rbw
          echo "{
            \"email\": \"$(cat ${email-path})\",
            \"base_url\": \"$(cat ${bw-url-path})\",
            \"pinentry\": \"${pkgs.pinentry-tty}/bin/pinentry\"
          }" > ${cfg_dir}/rbw/config.json
          chmod 700 ${cfg_dir}/rbw
          chmod 600 ${cfg_dir}/rbw/config.json
          chown -R lena:users ${cfg_dir}/rbw
        '';
      };
    };

  flake.modules.darwin.lena-rbw =
    { pkgs, lib, config, ... }:
    let
      # NB: relative path (no leading /), as in the legacy module; activation runs from /
      cfg_dir = "Users/lena/Library/Application\\ Support";
      hm = config.home-manager.users.lena;
      email-path = hm.sops.secrets.email.path;
      bw-url-path = hm.sops.secrets.bw-url.path;
    in
    {
      home-manager.users.lena.home.packages = with pkgs; [
        rbw
        pinentry-tty
      ];

      # after home-manager's activation, which is what decrypts the secrets read here
      system.activationScripts.postActivation.text = lib.mkAfter ''
        mkdir -p ${cfg_dir}/rbw
        echo "{
          \"email\": \"$(cat ${email-path})\",
          \"base_url\": \"$(cat ${bw-url-path})\",
          \"pinentry\": \"${pkgs.pinentry-tty}/bin/pinentry\"
        }" > ${cfg_dir}/rbw/config.json
        chmod 700 ${cfg_dir}/rbw
        chmod 600 ${cfg_dir}/rbw/config.json
        chown -R lena ${cfg_dir}/rbw
      '';
    };
}
