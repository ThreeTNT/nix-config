{
  flake.modules.homeManager.gui-utils = { pkgs, ... }: {
    home.packages = with pkgs; [
      playerctl
      wl-clipboard-rs
      pwvucontrol
      localsend
      gamescope
    ];
  };
}
