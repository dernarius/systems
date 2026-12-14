{
  description = "NixOS + home-manager configs for gnocchi (laptop), blahaj (desktop), girlboss (headless NAS) and assassin (Raspberry Pi 5, Home Assistant)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # declarative partitioning (girlboss, installed with nixos-anywhere)
    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Secure Boot; track release tags, not main
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Common Lisp terminal agent; keeps its own tested nixpkgs pin so
    # symbolics.cachix.org hits (see hosts/common/desktop.nix). Track release tags.
    autolith.url = "github:lambda-symbolics/autolith/v0.67.57";
    # Raspberry Pi 5 kernel/firmware/bootloader (assassin). Brings its own
    # nixpkgs pin, which assassin is built on, so nixos-raspberrypi.cachix.org
    # hits (see hosts/common/desktop.nix).
    # TODO: track release tags (v1.YYYYMMDD.N); the lock still holds the
    # untagged main rev the Pi ran before it moved into this repo.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      nixos-raspberrypi,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      pkgs-unstable = import nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };
      specialArgs = { inherit inputs pkgs-unstable; };

      mkHost =
        modules:
        nixpkgs.lib.nixosSystem {
          inherit system specialArgs;
          modules = [ ./hosts/common ] ++ modules;
        };

      # graphical machines: desktop module + home-manager for stk, with `home`
      # as the home-manager config
      mkDesktop =
        hostModule: home:
        mkHost [
          ./hosts/common/desktop.nix
          hostModule
          home-manager.nixosModules.home-manager
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              # existing hand-written dotfiles get moved aside instead of blocking activation
              backupFileExtension = "hm-bak";
              extraSpecialArgs = specialArgs;
              users.stk.imports = [ home ];
            };
          }
        ];
    in
    {
      nixosConfigurations = {
        gnocchi = mkDesktop ./hosts/gnocchi ./home;
        blahaj = mkDesktop ./hosts/blahaj ./home;
        # headless, no home-manager
        girlboss = mkHost [ ./hosts/girlboss ];
        # aarch64 on nixos-raspberrypi's nixpkgs; no ./hosts/common (x86 EFI)
        assassin = nixos-raspberrypi.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            nixos-raspberrypi.nixosModules.raspberry-pi-5.base
            ./hosts/assassin
          ];
        };
      };

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt-tree;
    };
}
