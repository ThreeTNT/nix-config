# Da nix config

One flake for every machine, laid out in the [dendritic pattern](https://github.com/mightyiam/dendritic):
every `.nix` file under `modules/` is a [flake-parts](https://flake.parts) module, loaded
automatically by [import-tree](https://github.com/vic/import-tree). A file describes one
*feature* and can contribute to several configuration classes at once:

```nix
# modules/core/fish.nix
{
  flake.modules.nixos.fish = { programs.fish.enable = true; };
  flake.modules.darwin.fish = { programs.fish.enable = true; };
  flake.modules.homeManager.fish = { config, ... }: { programs.fish.enable = true; /* ... */ };
}
```

Hosts are just modules that import the features they want.

## Layout

```
flake.nix            inputs + import-tree ./modules
modules/
  options.nix        host.* options (display, gpu, firmware) and my.dots
  core/              base system: base bundle, nix settings, shell, ssh, locale, boot, sound...
  network/           tailscale, resolved, avahi
  video/             desktop: niri, DMS (+ greeter), nvidia, theming (catppuccin, gtk, qt, cursors), fonts
  apps/              programs: editors, browsers, chat, gaming, ...
  lena/              lena's account, home-manager baseline, secrets, rbw
  rui/               rui's account
  agent/             the ops/automation account
  hosts/<name>/      one directory per machine (see below)
dots/                plain dotfiles, symlinked into ~/.config (see below)
packages/            local derivations (callPackage'd from modules)
```

Anything whose path has a component starting with `_` is skipped by import-tree. That's how
plain NixOS files live next to the modules, e.g. `hosts/celosia/_hardware-configuration.nix`
(imported by the host module itself).

## Module classes

| `flake.modules.<class>.<name>` | used by |
| --- | --- |
| `nixos` | NixOS hosts (`imports = with config.flake.modules.nixos; [ ... ]`) |
| `darwin` | nix-darwin hosts |
| `homeManager` | `home-manager.users.<user>.imports` |
| `generic` | any of the above (`nix-settings`) |

`nixos.base` / `darwin.base` bundle what every machine gets (nix settings, CLI tools, fish,
git, ssh, tailscale, locale, nh) and import the upstream home-manager and sops-nix modules.
Upstream modules like those, catppuccin and DMS are plain functions, so the module system
can't dedupe them: each is imported by exactly one of our modules.

## Hosts

| host | what | system |
| --- | --- | --- |
| `celosia` | desktop: niri + DMS, RTX 4090, Sunshine | `nixosConfigurations.celosia` |
| `marigold` | home server: zerotier, port-80 forward, PIA tunnel for the egress exit only | `nixosConfigurations.marigold` |
| `offsite-poller-<n>` | generic headless boxes (lena + agent, PIA tunnel for the egress exit only), one per `_machines/<n>/` | `nixosConfigurations.offsite-poller-<n>` |
| `hibiscus` | MacBook | `darwinConfigurations.hibiscus` |

Each `modules/hosts/<name>/` has a `flake.nix` (the `nixosSystem`/`darwinSystem` call), a
`configuration.nix` (the host module: which features to import, plus host-only settings) and
any number of other files that add to the same `flake.modules.nixos.<name>` module
(`network.nix`, ...). Secrets live in `secrets/` next to them.

`offsite-poller` is the exception: it's one generic role (`configuration.nix`) stamped out
once per directory in `_machines/`. Adding a poller means adding `_machines/<n>/` with its
`hardware-configuration.nix` and a `default.nix` (bootloader, `stateVersion`, and any extra
features for just that machine via the `nixos` arg); `flake.nix` picks it up as
`offsite-poller-<n>` with that hostname.

```sh
nh os switch .               # or: sudo nixos-rebuild switch --flake .#<host>
darwin-rebuild switch --flake .#hibiscus
```

The repo is expected at `~/nix-config` on every machine (`/etc/nixos` links to it): `dots/`
references it there.

## Users

- **lena**: `nixos.lena-user` is the account; `nixos.lena-home` / `darwin.lena-home` set up
  home-manager with the baseline every machine gets (fish, starship, git, ssh, helix, btop,
  fastfetch, ...). Hosts add more with `home-manager.users.lena.imports`. A host that wants a
  password for lena defines the sops secret `lena-passwd` (`neededForUsers = true`).
- **rui**: `nixos.rui-user`, a key-only wheel account with fish, bash and git.
- **agent**: `nixos.agent-user`, the automation/ops account (bash, wheel, networking and
  scripting tools) on marigold and the offsite-pollers.

## dots/

Config files that are nicer to edit as files than as Nix: fish, git, ssh, kitty, niri,
starship, DMS settings. Home-manager links them with `mkOutOfStoreSymlink` to
`my.dots` (default `~/nix-config/dots`), so edits apply immediately with no rebuild, and
changes apps make themselves (DMS's settings UI) show up as git diffs. The layout mirrors
`~/.config`. Nix doesn't check these files, so a typo only shows up when the app reloads.

`~/.ssh` is a symlink to `~/.config/ssh`; the first activation moves an existing `~/.ssh`
directory's contents there.

## Secrets

[sops-nix](https://github.com/Mic92/sops-nix). Host secrets (`modules/hosts/*/secrets/`) are
encrypted to that host's ssh host key; lena's user secrets (`modules/lena/secrets/`) to
`/var/lib/lena_id_ed25519`. The PIA account (`modules/network/secrets/pia.yaml`, used by
`nixos.pia`) is shared, encrypted to every host that imports it; edit it on one of them with
`pia-secrets-edit`. Each directory has its own `.sops.yaml`. `nix develop` gives a
shell with `sops` and `SOPS_AGE_KEY_CMD` set up.

## Adding things

- **a feature**: new file anywhere under `modules/` defining `flake.modules.<class>.<name>`,
  then add `<name>` to a host's (or lena's) import list.
- **a host**: `modules/hosts/<name>/` with `flake.nix`, `configuration.nix` importing
  `nixos.base` (+ whatever else), and `_hardware-configuration.nix` from `nixos-generate-config`.

## Todos

- Declarative flatpaks
- Celosia catppuccin theming
- Fully declarative firefox
- Decide on `lena/hyprland` and `lena/caelestia` (unported, unused since the switch to niri)
