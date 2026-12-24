# Steam Deck (Jovian-NixOS): Steam's gamescope session on boot, Plasma as the
# desktop session, decky-loader. Built on nixpkgs-unstable (Jovian only
# tracks unstable), so no ../common, which is on the stable release.
#
# Not reached with the YubiKey: `updater` (an RSA key) gets in over SSH and
# has passwordless sudo. Locally built paths are signed with the `pupa` key
# so the untrusted updater can copy them in: `just deploy-steamdeck`.
# Installed from an offline ISO (./installer.nix, `just steamdeck-installer`).
{ inputs, lib, pkgs, ... }:

{
  imports = [
    inputs.jovian.nixosModules.default
    inputs.disko.nixosModules.disko
    ./disko.nix
  ];

  hardware.graphics.enable32Bit = true;

  nixpkgs.config.allowUnfree = true;

  # Jovian swaps in Valve's pipewire fork but keeps nixpkgs' patches; the
  # unstable libcamera-0.8 compat patch doesn't apply to it, and Valve's tree
  # already handles libcamera >= 0.8 itself. Drop once Jovian/nixpkgs agree.
  # (Jovian's packages live in their own scope, so this has to run after its
  # overlay: mkAfter.)
  nixpkgs.overlays = lib.mkAfter [
    (final: prev: {
      jovianPackages = prev.jovianPackages.overrideScope (
        jfinal: jprev: {
          pipewire = jprev.pipewire.overrideAttrs (old: {
            patches = builtins.filter (
              p: !(lib.hasSuffix "libcamera-0.8-compat.patch" (toString p))
            ) (old.patches or [ ]);
          });
        }
      );
    })
  ];

  nix.settings.trusted-public-keys = [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    # `just deploy-steamdeck` signs with this one
    "pupa:YGCsma0iqJ5pRWp85aHsY2Vz2np8B/SVWpVe8KdMNBs="
  ];

  jovian.devices.steamdeck.enable = true;
  jovian.decky-loader.enable = true;

  services.desktopManager.plasma6.enable = true;

  jovian.steam = {
    enable = true;
    autoStart = true;
    user = "deck";
    desktopSession = "plasma";
  };

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "steamdeck";
  networking.networkmanager.enable = true;

  time.timeZone = "Europe/Vilnius";

  users.users.deck = {
    isNormalUser = true;
    description = "Steam Deck User";
    extraGroups = [
      "networkmanager"
      "render"
    ];
    packages = with pkgs; [
      firefox
      kdePackages.plasma-desktop
    ];
    initialPassword = "deck";
  };

  users.users.updater = {
    isNormalUser = true;
    hashedPassword = "!";
    description = "Remote update user";
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDnikyii9BwB+mC11O/5IWB5cAM8EAod4CQB3yzR2j9zdx90uehdR9Nhuwm9PZgXznbnMHgf1pTLjyjkiYOOqdrv9xw3JgjoZvP7BuNDxqGBLRsjo9473GjJg2BkIcQWSQ99FhPPu2cb5aaLH3zG9ayiIR/1Zk9zUj7pf1ALoksUUdoDO42h9jSY6OxvutVKAvLRUnxa8x1doVs6+SC+Ott7zLrhjk9CLZgJpkjiExGxGYpw+/wbev3vc4aXB0PS0I2rvgeyXSkcMi+3AHuw8UrTq1ari8suAOpWBNbyN2g8hFO45gXc8R/hPF3hV1GIbScIjFZarKxqON8lhyTNdlWXjnYEaM6BCKicuzeKmUK2wfSV52ZYJE5gnutENqNi19dWOlxWltIWqO/ZcN1tBPbvsCyPUzD0fcHVqXhuX/JQMBpUYMCg4430Pb4KM/pP9WVNlPAeo1O/0BpvZkbnnjqkvKL3xaUC7P0vXvQ/txKqRDtQUgTy1tUc5mBPkWizFk= stk@sugoi"
    ];
  };

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
  };

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  services.xserver.enable = true;

  # reachable as steamdeck.local for `just deploy-steamdeck`
  services.avahi = {
    enable = true;
    openFirewall = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
      publish-workstation = true;
    };
  };

  security.sudo = {
    enable = true;
    extraRules = [
      {
        users = [ "updater" ];
        commands = [
          {
            command = "ALL";
            options = [ "NOPASSWD" ];
          }
        ];
      }
    ];
  };

  system.stateVersion = "24.05"; # Did you read the comment?
}
