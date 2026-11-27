{
  flake.modules.homeManager.wechat = { pkgs, ... }: {
    home.packages = [ pkgs.wechat-uos ];
  };
}
