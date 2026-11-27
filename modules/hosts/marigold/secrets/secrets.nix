{
  flake.modules.nixos.marigold =
    { ... }:
    {
      sops = {

        secrets = {
          "wifi/home" = {
            sopsFile = ./wifi.yaml;
          };
          "wifi/bg1004" = {
            sopsFile = ./wifi.yaml;
          };
          "lena-passwd" = {
            sopsFile = ./passwd.yaml;
            neededForUsers = true;
          };
        };
      };
    };
}
