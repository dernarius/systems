# Read-only rsync module that offshore pulls the restic repos from
# (../offshore/pull.nix). The pull only reads: girlboss holds nothing that
# can reach offshore, so whoever owns girlboss can't touch the offsite copy.
#
# Plain rsync protocol, but only from the tailnet (WireGuard underneath), and
# the repos are restic-encrypted anyway.
#
# One file, not in the repo (copy in keepass, the same password as offshore's
# /etc/offshore/rsync-password):
#   /etc/rsyncd.secrets   root, 0600, one line: offshore:<password>
{ ... }:

{
  services.rsyncd = {
    enable = true;
    settings.sections.restic = {
      path = "/mnt/newtent/restic";
      comment = "restic repos, for offshore";
      # rest-server's files are 0600 restic
      uid = "restic";
      gid = "restic";
      "read only" = true;
      list = false;
      "auth users" = "offshore";
      "secrets file" = "/etc/rsyncd.secrets";
      # tailscale's CGNAT range only, not the LAN
      "hosts allow" = "100.64.0.0/10";
      "hosts deny" = "*";
    };
  };

  # don't serve the empty mountpoint before the pool is up
  systemd.services.rsync = {
    wants = [ "zfs-mount.service" ];
    after = [
      "zfs-import-newtent.service"
      "zfs-mount.service"
    ];
  };
}
