# Offsite copy of girlboss's restic repos (../girlboss/restic-server.nix).
#
# offshore pulls; girlboss never logs in here. Nightly, rsync mirrors
# /mnt/newtent/restic from girlboss's read-only rsync module
# (../girlboss/offshore-share.nix) into /srv/backup/restic, and only if that
# worked, btrbk takes a read-only btrfs snapshot of it. A compromised girlboss
# can at worst feed in garbage or deletions, and the snapshots from before
# that are out of its reach. Pruning on girlboss (`just backup-prune`) shows up
# here as deleted packs in the mirror; the snapshots keep them until they age
# out, so the retention below is how far back the offsite copy reaches.
#
# The repos are restic-encrypted and no restic password ever comes here.
#
# One file, not in the repo (copy in keepass, the same password as girlboss's
# /etc/rsyncd.secrets):
#   /etc/offshore/rsync-password   root, 0600
{ pkgs, ... }:

let
  # girlboss's tailscale address, as in the clients' rest: URLs
  girlboss = "100.114.225.72";
  mirror = "/srv/backup/restic";
in
{
  users.users.mirror = {
    isSystemUser = true;
    group = "mirror";
  };
  users.groups.mirror = { };

  systemd.tmpfiles.rules = [
    # `v` makes a btrfs subvolume, which is what btrbk snapshots
    "v ${mirror} 0700 mirror mirror -"
    "d /srv/backup/snapshots 0700 root root -"
    "d /etc/offshore 0700 root root -"
  ];

  systemd.services.offshore-pull = {
    description = "Mirror girlboss's restic repos";
    wants = [ "network-online.target" ];
    after = [
      "network-online.target"
      "tailscaled.service"
    ];
    # snapshot only a sync that finished
    onSuccess = [ "btrbk-offshore.service" ];
    serviceConfig = {
      Type = "oneshot";
      User = "mirror";
      Group = "mirror";
      LoadCredential = "rsync-password:/etc/offshore/rsync-password";
      Nice = 10;
      IOSchedulingClass = "idle";
      # 24: files vanished during the transfer. The packs are content-addressed
      # and never change; what vanishes is rest-server's temp files, or packs
      # a prune deleted mid-sync, which tomorrow's run sorts out.
      SuccessExitStatus = 24;
      ExecStart = builtins.concatStringsSep " " [
        "${pkgs.rsync}/bin/rsync"
        "--recursive --times --delete"
        # take the whole file list first: a snapshot file that's in the list
        # had its packs and index written before it, so they're in it too
        "--no-inc-recursive"
        "--chmod=D700,F600"
        "--partial-dir=.rsync-partial"
        "--timeout=600"
        "--exclude=/*/locks/"
        "--password-file=\${CREDENTIALS_DIRECTORY}/rsync-password"
        "--stats"
        "rsync://offshore@${girlboss}/restic/"
        "${mirror}/"
      ];
    };
  };

  systemd.timers.offshore-pull = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      # between the clients' 2-hourly backups would be nice, but they drift;
      # rsync copes with a backup running alongside (see above)
      OnCalendar = "04:30";
      RandomizedDelaySec = "15m";
      Persistent = true;
    };
  };

  services.btrbk.instances.offshore = {
    # started by offshore-pull, never on its own
    onCalendar = null;
    settings = {
      snapshot_preserve_min = "2d";
      snapshot_preserve = "14d 8w 12m";
      volume."/srv/backup" = {
        snapshot_dir = "snapshots";
        snapshot_create = "always";
        subvolume = "restic";
      };
    };
  };

  environment.systemPackages = [
    pkgs.btrbk
    pkgs.btrfs-progs
  ];
}
