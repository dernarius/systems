# Graphical machines: sway, greetd, audio, bluetooth, gaming. Imported for
# every host that also gets home-manager (see mkDesktop in flake.nix);
# headless machines only get ./default.nix.
{ lib, pkgs, ... }:

{
  imports = [ ./gaming.nix ];

  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  nix.settings = {
    extra-substituters = [
      # prebuilt autolith (github:lambda-symbolics/autolith)
      "https://symbolics.cachix.org"
      # prebuilt raspberry pi kernels/firmware (github:nvmd/nixos-raspberrypi)
      "https://nixos-raspberrypi.cachix.org"
    ];
    extra-trusted-public-keys = [
      "symbolics.cachix.org-1:Wdgpxequ4fzP4FAckIf4MqMG9OpNxWz6CttNwiGf4AI="
      "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
      # symbolics.cachix.org also serves paths pushed with nix-community's signature
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
  };

  networking.firewall.allowedTCPPorts = [
    # development stuff
    6969
    8000
    8080
  ];

  programs.gnupg.agent = {
    enable = true;
    pinentryPackage = pkgs.pinentry-curses;
    enableSSHSupport = true;
  };

  # The compositor itself is installed system-wide so greetd, polkit and the
  # portals are wired up; its configuration lives in home/sway.nix.
  programs.sway = {
    enable = true;
    package = pkgs.swayfx;
    wrapperFeatures.gtk = true;
  };

  services.greetd = {
    enable = true;
    settings = rec {
      initial_session = {
        command = "${pkgs.swayfx}/bin/sway";
        user = "stk";
      };
      default_session = initial_session;
    };
  };

  xdg.portal = {
    enable = true;
    wlr.enable = true;
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
  };

  # needs a setuid wrapper, so it can't come from home-manager
  programs.wshowkeys.enable = true;

  # hyprlock (configured in home/hyprlock.nix) authenticates through this
  # with the YubiKey too: touch it instead of typing (./yubikey.nix)
  security.pam.services.hyprlock.u2f.enable = true;

  # polkit (run0, GUI prompts) locally: touch the YubiKey, or the password
  # without it. NixOS lets the agent helper reach /dev/hidraw for this.
  security.pam.services.polkit-1 = {
    u2f.enable = true;
    # "Please touch the device." in run0's terminal
    rules.auth.u2f.settings.cue = lib.mkForce true;
  };

  programs.thunar = {
    enable = true;
    plugins = with pkgs; [
      thunar-archive-plugin
      thunar-volman
      thunar-shares-plugin
    ];
  };
  services.gvfs.enable = true;
  services.tumbler.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };
  services.pulseaudio.enable = false;

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };
  services.blueman.enable = true;

  services.gnome.gnome-keyring.enable = true;

  # PC speaker for `beep`. NixOS's modprobe.d carries Ubuntu's blacklist,
  # which keeps pcspkr from autoloading; naming it here loads it anyway.
  # beep writes to the speaker's evdev node, so give that to the beep group
  # (the rule beep's upstream ships) instead of making beep setuid.
  boot.kernelModules = [ "pcspkr" ];
  environment.systemPackages = [ pkgs.beep ];
  users.groups.beep = { };
  users.users.stk.extraGroups = [ "beep" ];
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="input", ATTRS{name}=="PC Speaker", ENV{DEVNAME}!="", GROUP="beep", MODE="0620"
  '';

  services.keyd = {
    enable = true;
    keyboards.default = {
      ids = [ "*" ];
      settings.main.capslock = "overload(control, esc)";
    };
  };
}
