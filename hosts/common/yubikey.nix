# YubiKey (FIDO2-only Security Key): SSH between all machines, hyprlock and
# local run0 by touch, passwordless run0 over SSH. sudo always asks for the
# password.
#
# sshd only accepts security-key (sk-*) keys, so every remote session was
# opened with the YubiKey touched. run0 (polkit) skips authentication exactly
# when called from a remote logind session; locally it takes a touch or the
# password (./desktop.nix).
{
  config,
  lib,
  pkgs,
  ...
}:

let
  # ~/.ssh/id_ed25519_sk on each workstation (`ssh-keygen -t ed25519-sk`,
  # see the README). The private half is only a handle: useless without the
  # YubiKey.
  sshKeys = [
    "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIHv5AXj5Fm7cvgIGEkIq3MtiMFPKYFhYLhZRYmeinVpVAAAABHNzaDo= stk@blahaj (yubikey)"
    "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIFMgBooczD0RPdRGJx1ROBJdTyCWGJMpoWXDtkNcM/SUAAAABHNzaDo= stk@gnocchi (yubikey)"
  ];

  # `pamu2fcfg -u stk -o pam://stk -i pam://stk`. The fixed origin/appid
  # (instead of the default pam://<hostname>) makes one credential work on
  # every machine.
  u2fKeys = pkgs.writeText "u2f-keys" ''
    stk:z6RTl8MY7BXcwd0hrmjVyTFp1K+BwmPJ0ya84V9jaVo1fbV+SvqEEI3NG7xnamM4csudyrGZak9rq/1Je/pMgw==,32TXAL6KR0Wiip6nS2wODlEy98kypPlv7t3408o9YZq1AI9Oj8kgllIWxfojhvzyzDnhIGodIVQQJAKlhNZK7g==,es256,+presence
  '';

  loginctl = "${config.systemd.package}/bin/loginctl";
in
{
  users.users.stk.openssh.authorizedKeys.keys = sshKeys;

  services.openssh = {
    enable = true;
    openFirewall = lib.mkDefault true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      # security keys only, so any other key (~/.ssh/authorized_keys
      # included) is refused
      PubkeyAcceptedAlgorithms = "sk-ssh-ed25519@openssh.com,sk-ecdsa-sha2-nistp256@openssh.com";
    };
  };

  # run0 (and anything else asking polkit) in an SSH session: no prompt.
  # subject.session is the caller's logind session; logind takes it from the
  # process's cgroup, which the user can't move into another session's scope.
  security.polkit.extraConfig = ''
    polkit.addRule(function (action, subject) {
      if (!subject.isInGroup("wheel") || !subject.session) return polkit.Result.NOT_HANDLED;
      try {
        var remote = polkit.spawn(["${loginctl}", "show-session", "--property=Remote", "--value", subject.session]);
        if (remote.trim() == "yes") return polkit.Result.YES;
      } catch (e) {}
      return polkit.Result.NOT_HANDLED;
    });
  '';

  # Touch the key instead of typing the password: enabled per service in
  # ./desktop.nix (hyprlock, polkit-1). security.pam.u2f.enable stays off so
  # nothing else (sudo, login) takes the key.
  security.pam.u2f.settings = {
    authfile = u2fKeys;
    origin = "pam://stk";
    appid = "pam://stk";
  };

  environment.systemPackages = [ pkgs.pam_u2f ];
}
