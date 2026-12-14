# YubiKey (FIDO2-only Security Key): SSH between all machines, hyprlock
# unlock, and passwordless sudo/run0 over SSH.
#
# sshd only accepts security-key (sk-*) keys, so every remote session was
# opened with the YubiKey touched. sudo and run0 skip the password exactly
# when they are called from a remote logind session; local sessions (and
# processes outside any session, like user services) still need the password.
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
  ];

  # `pamu2fcfg -u stk -o pam://stk -i pam://stk`. The fixed origin/appid
  # (instead of the default pam://<hostname>) makes one credential work on
  # every machine.
  u2fKeys = pkgs.writeText "u2f-keys" ''
    stk:z6RTl8MY7BXcwd0hrmjVyTFp1K+BwmPJ0ya84V9jaVo1fbV+SvqEEI3NG7xnamM4csudyrGZak9rq/1Je/pMgw==,32TXAL6KR0Wiip6nS2wODlEy98kypPlv7t3408o9YZq1AI9Oj8kgllIWxfojhvzyzDnhIGodIVQQJAKlhNZK7g==,es256,+presence
  '';

  busctl = "${config.systemd.package}/bin/busctl";
  loginctl = "${config.systemd.package}/bin/loginctl";

  # For pam_exec: succeeds iff the process running PAM (our parent, sudo) is
  # in a remote logind session. logind takes the session from the process's
  # cgroup, which the user can't move into another session's scope.
  inRemoteSession = pkgs.writeShellScript "in-remote-session" ''
    unset DBUS_SYSTEM_BUS_ADDRESS
    path=$(${busctl} call org.freedesktop.login1 /org/freedesktop/login1 \
      org.freedesktop.login1.Manager GetSessionByPID u "$PPID") || exit 1
    path=''${path#o \"}
    path=''${path%\"}
    remote=$(${busctl} get-property org.freedesktop.login1 "$path" \
      org.freedesktop.login1.Session Remote) || exit 1
    [ "$remote" = "b true" ]
  '';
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

  # sudo: no password in a remote session
  security.pam.services.sudo.rules.auth.remote-session = {
    order = config.security.pam.services.sudo.rules.auth.unix.order - 50;
    control = "sufficient";
    modulePath = "${pkgs.linux-pam}/lib/security/pam_exec.so";
    args = [
      "quiet"
      "${inRemoteSession}"
    ];
  };

  # run0 (and anything else asking polkit): same rule. subject.session is the
  # caller's logind session.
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

  # hyprlock: touch the key instead of typing the password. Only hyprlock
  # uses it; security.pam.u2f.enable stays off so no other service does.
  # (enabled for it in ./desktop.nix)
  security.pam.u2f.settings = {
    authfile = u2fKeys;
    origin = "pam://stk";
    appid = "pam://stk";
  };

  environment.systemPackages = [ pkgs.pam_u2f ];
}
