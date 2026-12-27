# WebDAV share of the library and torrents, read-write:
# http://qunty.fyi:9800/{library,torrents}/
#
# Plain HTTP, so it only listens on the tailscale address (WireGuard
# underneath), like ./restic-server.nix.
#
# One file, not in the repo (copy in keepass); without it the service won't
# start:
#   /etc/webdav.env   root, 0600, one line: WEBDAV_PASSWORD=<password>
{ ... }:

let
  root = "/srv/webdav";
in
{
  services.webdav = {
    enable = true;
    # has to be able to write to both directories
    user = "server";
    group = "server";
    environmentFile = "/etc/webdav.env";
    settings = {
      address = "100.114.225.72";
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

  systemd.services.webdav = {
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
      # webdav serves a single directory, so the two are put together under
      # one that only exists in the service's own mount namespace. The rest
      # of the pool isn't visible to it at all.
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
}
