# Raspberry Pi 5 running Home Assistant. Built with nixos-raspberrypi's
# nixosSystem (see flake.nix), on its own nixpkgs pin, so it doesn't get
# ../common: that one assumes an x86 EFI machine. Deployed over SSH with
# `just deploy assassin`: built on the desktop (aarch64 through binfmt
# emulation, ../common/desktop.nix) and copied over, never on the Pi.
{ inputs, ... }:

{
  imports = [
    # sshd + security-key logins for stk, run0 over SSH
    ../common/yubikey.nix
    ../common/signing.nix
    inputs.disko.nixosModules.disko
    ./disko.nix
    ./home-assistant.nix
    ./tv-mode.nix
    ./backup.nix
  ];

  boot.loader.raspberry-pi.bootloader = "kernel";

  networking.hostName = "assassin";
  networking.networkmanager.enable = true;

  # no password: in over SSH with the YubiKey (../common/yubikey.nix), then
  # run0, which skips authentication in a remote session
  users.users.stk = {
    isNormalUser = true;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };

  nix.settings = {
    # `just deploy` copies unsigned, locally built paths in as stk; wheel
    # already gets root through run0
    trusted-users = [ "@wheel" ];
  };

  # fancy bravia tv wants SSL over the local network, but HA doesn't speak it
  services.nginx = {
    enable = true;
    virtualHosts."bravia-tv-proxy" = {
      listen = [
        {
          addr = "127.0.0.2";
          port = 80;
        }
      ];
      locations."/" = {
        proxyPass = "https://192.168.88.228";
        extraConfig = ''
          proxy_ssl_verify off;
        '';
      };
    };
  };

  # local network discovery; HA also resolves other .local names through it
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    publish = {
      enable = true;
      addresses = true;
      workstation = true;
    };
  };

  services.tailscale.enable = true;

  system.stateVersion = "25.11"; # Did you read the comment?
}
