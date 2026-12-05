# restic backups of ~ to the append-only rest-server on girlboss
# (hosts/girlboss/restic-server.nix), every 2 hours.
#
# Two files per host, not in the repo (copies in keepass):
#   ~/.config/restic/password  the repository password
#   ~/.config/restic/env       RESTIC_REST_USERNAME=<host>, RESTIC_REST_PASSWORD=...
#
# `restic-girlboss` is restic with this repo and its credentials set
# (snapshots, restore, mount, ...). Append-only means no forget/prune from
# here; that's `just backup-prune <host>` on girlboss.
{
  config,
  lib,
  osConfig,
  ...
}:

let
  cfg = config.backup;
  home = config.home.homeDirectory;
  secrets = "${config.xdg.configHome}/restic";
  # everything home-manager writes into ~ is rebuilt from this repo
  managedFiles = map (f: f.target) (lib.filter (f: f.enable) (lib.attrValues config.home.file));
in
{
  options.backup = {
    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      description = "Paths relative to the home directory to leave out.";
    };
    repository = lib.mkOption {
      type = lib.types.str;
      default = "rest:http://qunty.fyi:8000/${osConfig.networking.hostName}/";
    };
  };

  config = {
    backup.exclude = [
      ".cache"
      ".bun"
      ".mozilla"
      ".steam"
      ".local/share/Steam"
      "Games"
      ".config/discord/Cache"
      "Emulation/roms"
      # home-manager / nix profile state, recreated on activation
      ".nix-profile"
      ".local/state/nix"
      ".local/state/home-manager"
      # the credentials for this very backup; they're in keepass
      ".config/restic"
    ];

    services.restic = {
      enable = true;
      backups.girlboss = {
        inherit (cfg) repository;
        passwordFile = "${secrets}/password";
        environmentFile = "${secrets}/env";
        initialize = true;
        paths = [ home ];
        # anchored, so `Games` doesn't also drop some project's Games/ dir
        exclude = map (path: "${home}/${path}") (lib.unique (cfg.exclude ++ managedFiles));
        timerConfig = {
          OnBootSec = "2 hours";
          OnUnitActiveSec = "2 hours";
        };
      };
    };
  };
}
