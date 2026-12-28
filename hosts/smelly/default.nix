# Steam Deck (Jovian-NixOS): Steam's gamescope session on boot, Plasma as the
# desktop session, decky-loader. Built on nixpkgs-unstable (Jovian only
# tracks unstable), so no ../common/default.nix, which is for the stable hosts.
#
# In over SSH as stk with the YubiKey (../common/yubikey.nix), like every other
# machine; `deck` is the one that plays. Deployed with `just deploy smelly`.
# Installed from an offline ISO (./installer.nix, `just smelly-installer`).
{
  inputs,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    inputs.jovian.nixosModules.default
    inputs.disko.nixosModules.disko
    ./disko.nix
    # sshd + security-key logins for stk, run0 over SSH
    ../common/yubikey.nix
    ../common/signing.nix
    ../common/retroarch.nix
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
            patches = builtins.filter (p: !(lib.hasSuffix "libcamera-0.8-compat.patch" (toString p))) (
              old.patches or [ ]
            );
          });
        }
      );
    })
  ];

  # stk deliberately isn't a trusted nix user: locally built paths only get in
  # signed with the `pupa` key (../common/signing.nix), which `just deploy` does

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
  # the firmware's landscape text mode; the default one has the generation menu
  # sideways (the kernel's panel_orientation below comes too late for it)
  boot.loader.systemd-boot.consoleMode = "5";
  boot.loader.efi.canTouchEfiVariables = true;

  # splash instead of boot messages; everything still lands in the journal
  boot.plymouth.enable = true;
  boot.consoleLogLevel = 3;
  boot.kernelParams = [
    "quiet"
    "udev.log_level=3"
    "systemd.show_status=auto"
    # The panel is a portrait 800x1280 one mounted on its side. The kernel has
    # the same orientation in its quirks for both the LCD and the OLED deck;
    # this sets it whatever the DMI data or the mode. Plymouth and the console
    # both turn the picture by it.
    "video=eDP-1:panel_orientation=right_side_up"
  ];

  networking.hostName = "smelly";
  networking.networkmanager.enable = true;

  # `run0 tailscale up` once after the install
  services.tailscale = {
    enable = true;
    useRoutingFeatures = "client";
  };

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

  # no password: in over SSH with the YubiKey, then run0, which skips
  # authentication in a remote session
  users.users.stk = {
    isNormalUser = true;
    description = "Stanislovas";
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };

  services.xserver.enable = true;

  # reachable as smelly.local on the LAN
  services.avahi = {
    enable = true;
    openFirewall = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
      publish-workstation = true;
    };
  };

  system.stateVersion = "24.05"; # Did you read the comment?
}
