{
  flake.modules.nixos.locale = {
    time.timeZone = "America/Toronto";
    i18n.defaultLocale = "en_CA.UTF-8";
    i18n.extraLocaleSettings = {
      LC_TIME = "en_CA.UTF-8";
      LC_MONETARY = "en_CA.UTF-8";
      LC_MEASUREMENT = "en_CA.UTF-8";
    };
  };

  flake.modules.darwin.locale = {
    time.timeZone = "America/Toronto";
  };
}
