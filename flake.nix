{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";

    import-tree.url = "github:vic/import-tree";

    nix-darwin.url = "github:LnL7/nix-darwin";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager/master";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix/master";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    catppuccin.url = "github:catppuccin/nix";
    catppuccin.inputs.nixpkgs.follows = "nixpkgs";

    niri-nix = {
      url = "github:epireyn/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dms = {
      url = "github:AvengeMedia/DankMaterialShell/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dms-plugin-registry = {
      url = "github:AvengeMedia/dms-plugin-registry";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-vscode-extensions.url = "github:nix-community/nix-vscode-extensions";
    nix-vscode-extensions.inputs.nixpkgs.follows = "nixpkgs";

    dolphin-overlay.url = "github:rumboon/dolphin-overlay";

    # agent skills (pdf, xlsx, claude-api, ...) linked into opencode's skills dir
    anthropic-skills.url = "github:anthropics/skills";
    anthropic-skills.flake = false;

    spicetify-nix.url = "github:Gerg-L/spicetify-nix";
    spicetify-nix.inputs.nixpkgs.follows = "nixpkgs";

  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      # add more systems as necessary
      systems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];

      perSystem =
        { pkgs, ... }:
        {
          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              python314
              (python314.withPackages (
                ps: with ps; [
                  requests
                ]
              ))
              ty
              nixd
              nixfmt
              nixfmt-tree
            ];

            SOPS_AGE_KEY_CMD = "sudo ssh-to-age -private-key -i /etc/ssh/ssh_host_ed25519_key";
          };
        };

      imports = [
        # enables flake.modules.<class>.<name>
        inputs.flake-parts.flakeModules.modules
        # every .nix file under modules/ is a flake-parts module;
        # paths with a component starting with `_` are skipped
        (inputs.import-tree ./modules)
      ];
    };
}
