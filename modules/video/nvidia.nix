{
  flake.modules.nixos.nvidia-gpu = { config, ... }: {
    # No global cudaSupport: it turns every CUDA-capable package (thunderbird ->
    # onnxruntime -> opencv, ...) into a variant the binary cache doesn't build.
    # Enable it per devshell/package where CUDA compute is actually needed.
    nixpkgs.config.allowUnfree = true;

    # btop reads GPU stats through NVML (libnvidia-ml), which it can only find with
    # the driver runpath its cudaSupport flag adds; that used to come from the global
    # cudaSupport. Cheap: no CUDA toolkit, just a rebuild of btop.
    nixpkgs.overlays = [
      (final: prev: { btop = prev.btop.override { cudaSupport = true; }; })
    ];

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

        # newest of beta/production; "beta" alone can lag behind (595 while production
        # was 620) and then stops building against new kernels
        package = config.boot.kernelPackages.nvidiaPackages.latest;
      };
    };
  };
}
