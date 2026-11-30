{
  inputs,
  config,
  lib,
  ...
}:
let
  # Every directory in _machines/ is one poller: _machines/<n>/ becomes
  # nixosConfigurations.offsite-poller-<n> with hostname offsite-poller-<n>.
  # Its default.nix holds what differs per machine (hardware, bootloader, stateVersion).
  machines = lib.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./_machines));

  mkPoller =
    n:
    lib.nameValuePair "offsite-poller-${n}" (
      inputs.nixpkgs.lib.nixosSystem {
        # lets _machines/<n>/ pull in extra features: `{ nixos, ... }: { imports = [ nixos.foo ]; }`
        specialArgs.nixos = config.flake.modules.nixos;
        modules = [
          config.flake.modules.nixos.offsite-poller
          ./_machines/${n}
          { networking.hostName = "offsite-poller-${n}"; }
        ];
      }
    );
in
{
  flake.nixosConfigurations = lib.listToAttrs (map mkPoller machines);
}
