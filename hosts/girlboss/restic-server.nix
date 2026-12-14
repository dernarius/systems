# restic REST server for the desktops' backups (home/backup.nix), in
# append-only mode: a client can add snapshots but not delete or rewrite any,
# so a compromised machine can't take its backups with it. Pruning happens
# here on girlboss instead (`just backup-prune <host>`).
#
# Each host logs in as itself and, with private repos, only reaches
# rest:http://qunty.fyi:8000/<host>/. Only bcrypt hashes are here; the
# passwords live in ~/.config/restic/env on each host and in keepass.
{ lib, pkgs, ... }:

let
  dataDir = "/mnt/newtent/restic";
in
{
  services.restic.server = {
    enable = true;
    # tailscale only: the traffic is plain HTTP. FreeBind on the socket lets
    # it bind before tailscale0 is up.
    listenAddress = "100.114.225.72:8000";
    inherit dataDir;
    appendOnly = true;
    privateRepos = true;
    htpasswd-file = pkgs.writeText "restic-htpasswd" ''
      gnocchi:$2y$05$A62FXP41wk/I.wvjuSmZNOM2/mTe9GJ7A5pwDHmxp.Q6IRG2yX9uS
      blahaj:$2y$05$1KV1c/rcPBpTs6YUyn4X2eXZ.SMcGiX5KdUHA5f.T9jeDg1GMnl0O
      assassin:$2y$05$6OpTYx01E6Geh2sNsP5D4eGCcRyGqoL1G4zqdLpF1BR2.YMUt/2d6
    '';
  };

  # The module would create dataDir as the restic user's home during
  # activation, which at boot runs before the pool is mounted, leaving a
  # stray directory on the root disk under the mountpoint. tmpfiles runs
  # after local-fs.target, i.e. after zfs-mount.
  users.users.restic.createHome = lib.mkForce false;
  systemd.tmpfiles.rules = [ "d ${dataDir} 0700 restic restic -" ];
  systemd.services.restic-rest-server = {
    wants = [ "zfs-mount.service" ];
    after = [
      "zfs-import-newtent.service"
      "zfs-mount.service"
    ];
  };

  # for pruning and checks on the repos directly
  environment.systemPackages = [ pkgs.restic ];
}
