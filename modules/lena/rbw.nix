let
  # rbw (CLI bitwarden), with its config.json rendered from lena's secrets by her
  # home-manager sops-nix. That only has the secrets once she's logged in (a user
  # service decrypts them into /run/user/<uid>, which a reboot empties), so the
  # file can't be written at system activation: it came out with empty values on
  # every boot. Each platform links the rendered file to where rbw looks for it.
  rbwHome =
    { config, pkgs, ... }:
    {
      home.packages = with pkgs; [
        rbw
        pinentry-tty
      ];

      sops.templates."rbw-config.json".content = builtins.toJSON {
        email = config.sops.placeholder.email;
        base_url = config.sops.placeholder.bw-url;
        pinentry = "${pkgs.pinentry-tty}/bin/pinentry";
      };
    };

  renderedConfig =
    config: config.lib.file.mkOutOfStoreSymlink config.sops.templates."rbw-config.json".path;
in
{
  flake.modules.nixos.lena-rbw = {
    home-manager.users.lena =
      { config, ... }:
      {
        imports = [ rbwHome ];
        xdg.configFile."rbw/config.json".source = renderedConfig config;
      };
  };

  flake.modules.darwin.lena-rbw = {
    home-manager.users.lena =
      { config, ... }:
      {
        imports = [ rbwHome ];
        home.file."Library/Application Support/rbw/config.json".source = renderedConfig config;
      };
  };
}
