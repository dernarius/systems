# WebDAV and SFTP shares of the library and torrents, read-write:
#   http://qunty.fyi:9800/{library,torrents}/
#   sftp://stk@qunty.fyi:2022/{library,torrents}/
#
# Tailscale address only, like ./restic-server.nix: WebDAV is plain HTTP, and
# both take a password.
#
# SFTP is its own daemon rather than the system sshd, which only takes
# security keys and whose sessions get passwordless run0
# (../common/yubikey.nix). sftpgo has its own user and no shell, PAM or logind
# session.
#
# One file, not in the repo (copy in keepass); without it neither service
# starts:
#   /etc/webdav.env   root, 0600, one line: WEBDAV_PASSWORD=<password>
{ lib, pkgs, ... }:

let
  address = "100.114.225.72";
  passwordFile = "/etc/webdav.env";
  root = "/srv/share";

  unit = {
    wants = [ "zfs-mount.service" ];
    after = [
      "zfs-import-newtent.service"
      "zfs-mount.service"
      "tailscaled.service"
    ];
    # binding fails until tailscale0 has its address: keep retrying
    startLimitIntervalSec = 0;
    serviceConfig = {
      RestartSec = 5;
      # Both servers serve a single directory, so the two are put together
      # under one that only exists in the service's own mount namespace. The
      # rest of the pool isn't visible to it at all.
      TemporaryFileSystem = [
        "/srv:ro"
        "/mnt:ro"
      ];
      BindPaths = [
        "/mnt/newtent/library:${root}/library"
        "/mnt/newtent/torrents:${root}/torrents"
      ];
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };
in
{
  services.webdav = {
    enable = true;
    # has to be able to write to both directories
    user = "server";
    group = "server";
    environmentFile = passwordFile;
    settings = {
      inherit address;
      port = 9800;
      directory = root;
      permissions = "CRUD";
      users = [
        {
          username = "stk";
          password = "{env}WEBDAV_PASSWORD";
        }
      ];
    };
  };

  systemd.services.webdav = unit;

  systemd.services.sftp = lib.mkMerge [
    unit
    {
      description = "SFTP server";
      wantedBy = [ "multi-user.target" ];
      environment.SFTPGO_SFTPD__BINDINGS__0__ADDRESS = address;
      # the password goes through a pipe to stay out of the command line
      script = ''
        : "''${WEBDAV_PASSWORD:?not set in ${passwordFile}}"
        exec ${lib.getExe pkgs.sftpgo} portable \
          --config-dir "$STATE_DIRECTORY" \
          --directory ${root} \
          --sftpd-port 2022 \
          --username stk \
          --password-file <(printf %s "$WEBDAV_PASSWORD") \
          --permissions '*'
      '';
      serviceConfig = {
        User = "server";
        Group = "server";
        EnvironmentFile = passwordFile;
        Restart = "always";
        # the host keys, generated on the first start
        StateDirectory = "sftp";
        StateDirectoryMode = "0700";
        WorkingDirectory = "/var/lib/sftp";
      };
    }
  ];
}
