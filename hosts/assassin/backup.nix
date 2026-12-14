# restic backup of Home Assistant's state to the append-only rest-server on
# girlboss (../girlboss/restic-server.nix), nightly. The same setup as
# home/backup.nix, but as a system service: there's no home-manager here,
# and /var/lib/hass belongs to the hass user.
#
# Two files, not in the repo (copies in keepass):
#   /root/.config/restic/password  the repository password
#   /root/.config/restic/env       RESTIC_REST_USERNAME=assassin, RESTIC_REST_PASSWORD=...
#
# `run0 restic-girlboss ...` is restic with this repo and its credentials set.
{ config, ... }:

let
  hass = config.services.home-assistant.configDir;
  secrets = "/root/.config/restic";
in
{
  services.restic.backups.girlboss = {
    repository = "rest:http://qunty.fyi:8000/${config.networking.hostName}/";
    passwordFile = "${secrets}/password";
    environmentFile = "${secrets}/env";
    initialize = true;
    paths = [ hass ];
    exclude = [
      "${hass}/*.log*"
      "${hass}/tts"
    ];
    # The recorder and ZHA (zigbee.db, the paired devices) keep SQLite
    # databases that are written to all the time; stop HA for the few seconds
    # the snapshot takes so they're consistent. The cleanup command runs even
    # if the backup fails.
    backupPrepareCommand = "systemctl stop home-assistant.service";
    backupCleanupCommand = "systemctl start home-assistant.service";
    timerConfig = {
      # the Pi runs on UTC: ~03:00 in Vilnius, when nobody is using the lights
      OnCalendar = "01:00";
      Persistent = true;
      RandomizedDelaySec = "15m";
    };
  };
}
