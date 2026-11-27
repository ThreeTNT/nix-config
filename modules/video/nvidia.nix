{
  flake.modules.nixos.nvidia-gpu = { config, ... }: {
    nixpkgs.config = {
      allowUnfree = true;
      cudaSupport = true;
    };

    services.xserver = {
      enable = true;
      videoDrivers = [ "nvidia" ];
    };

    environment.sessionVariables = {
      LIBVA_DRIVER_NAME = "nvidia";
      GBM_BACKEND = "nvidia-drm";
      __GLX_VENDOR_LIBRARY_NAME = "nvidia";
    };

    hardware = {
      graphics.enable = true;

      nvidia = {
        # sets nvidia-drm.modeset=1 in kernel parameters
        modesetting.enable = true;
        # allows saving of GPU memory to /tmp for sleep purposes
        powerManagement.enable = true;
        # disallows full power-offs during sleep, but that only applies to some specific laptops anyways.
        powerManagement.finegrained = false;
        # uses open source kernel modules
        open = true;
        nvidiaSettings = true;

        package = config.boot.kernelPackages.nvidiaPackages.beta;
      };
    };
  };
}
