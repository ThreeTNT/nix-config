{
  # celosia's hardware tweaks; filesystems, microcode and the base initrd modules come
  # from the generated _hardware-configuration.nix
  flake.modules.nixos.celosia = { config, lib, ... }: {
    boot.initrd.availableKernelModules = [
      "usb_storage"
      "sd_mod"
    ];
    boot.kernelModules = [
      "uinput"
    ];

    services.tuned.enable = true;

    hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

    hardware.i2c.enable = true;

    hardware.spacenavd.enable = true;
    services.samba.enable = true;
    services.samba.winbindd.enable = true;

    boot.extraModprobeConfig = ''
      options snd-hda-intel probe_mask=1
    '';

    services.udev.extraRules = ''
      KERNEL=="uinput", SUBSYSTEM=="misc", MODE="0660", GROUP="input", OPTIONS+="static_node=uinput"

      # Keychron Launcher (WebHID)
      KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3434", MODE="0660", GROUP="input"

      # STM32 DFU bootloader (firmware flashing)
      SUBSYSTEM=="usb", ATTRS{idVendor}=="0483", ATTRS{idProduct}=="df11", MODE="0660", GROUP="input"
    '';

    services.libinput = {
      enable = true;
      mouse = {
        accelProfile = "flat";
        accelSpeed = "0";
      };
    };
  };
}
