# The GNOME keyring (thunar/gvfs share passwords, browsers, ...) opens with a
# touch of the YubiKey at login, right after hyprlock. PAM can't do it: the
# keyring needs a password to decrypt with, and neither greetd's autologin nor
# pam_u2f has one. So the key derives it (FIDO2 hmac-secret).
#
# Once per machine: `keyring-yubikey enroll`. Until then nothing happens at
# login.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  keyring-yubikey = pkgs.writeShellApplication {
    name = "keyring-yubikey";
    runtimeInputs = with pkgs; [
      libfido2
      libnotify
      python3
      systemd
    ];
    text = ''exec python3 ${./keyring-yubikey.py} "$@"'';
  };
in
{
  options.keyring.unlockCommand = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    default = "${lib.getExe keyring-yubikey} unlock";
    description = "Unlock the keyring with the YubiKey, if it's enrolled.";
  };

  config = {
    home.packages = [ keyring-yubikey ];

    # otherwise ./hyprlock.nix runs it once the screen is unlocked
    wayland.windowManager.sway.config.startup = lib.mkIf (!config.hyprlock.lockOnLogin) [
      { command = config.keyring.unlockCommand; }
    ];
  };
}
