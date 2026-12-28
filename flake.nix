{
  description = "NixOS + home-manager configs for gnocchi (laptop), blahaj (desktop), girlboss (headless NAS), assassin (Raspberry Pi 5, Home Assistant), offshore (Orange Pi Zero3, offsite backups) and smelly (Steam Deck, Jovian)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs?ref=nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # declarative partitioning (girlboss, offshore; installed with nixos-anywhere)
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
    # hits (see hosts/common/desktop.nix). Tracks main, not release tags, so
    # a plain `nix flake update` moves the Pi along, its NixOS release included.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";
    # Steam Deck support (smelly). Only tracks nixos-unstable, so the deck
    # is built on nixpkgs-unstable; tracks the default branch like
    # nixos-raspberrypi, so a plain `nix flake update` moves it.
    jovian = {
      url = "github:Jovian-Experiments/Jovian-NixOS";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    # downloads games from the NAS, next to RetroArch (hosts/common/retroarch.nix)
    skrynia = {
      url = "github:dernarius/skrynia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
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
        # aarch64 (Orange Pi Zero3) on the main nixpkgs; no ./hosts/common either
        offshore = nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [ ./hosts/offshore ];
        };
        # Steam Deck on nixpkgs-unstable (Jovian); no ./hosts/common/default.nix
        smelly = nixpkgs-unstable.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs; };
          modules = [ ./hosts/smelly ];
        };
      };

      # offline installer ISO for the deck: `just smelly-installer`
      packages.${system}.smelly-installer =
        (nixpkgs-unstable.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs;
            smelly = self.nixosConfigurations.smelly.config.system.build.toplevel;
          };
          modules = [ ./hosts/smelly/installer.nix ];
        }).config.system.build.isoImage;

      # one-off SD card that installs offshore: `just offshore-installer`
      packages.aarch64-linux.offshore-installer =
        (nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs;
            sshKeys = self.nixosConfigurations.offshore.config.users.users.stk.openssh.authorizedKeys.keys;
          };
          modules = [ ./hosts/offshore/installer.nix ];
        }).config.system.build.sdImage;

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt-tree;
    };
}
