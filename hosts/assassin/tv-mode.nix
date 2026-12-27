# Switches blahaj into TV mode when the living room TV goes to its HDMI input,
# and back to the desk when it leaves, over the toggle-only sshd port in
# ../blahaj/tv-mode.nix.
#
# The key isn't in the repo: /var/lib/hass/tv-mode, which has to belong to hass
# (its public half is in tvModeKeys on blahaj). To try it by hand:
#
#   run0 -u hass ssh blahaj-tv-mode on
{ config, pkgs, ... }:

let
  tv = "media_player.k_75xr90";
  input = "HDMI 4";
  ssh = "${pkgs.openssh}/bin/ssh blahaj-tv-mode";
in
{
  programs.ssh = {
    extraConfig = ''
      Host blahaj-tv-mode
        HostName blahaj
        Port 2222
        User stk
        IdentityFile ${config.services.home-assistant.configDir}/tv-mode
        IdentitiesOnly yes
        BatchMode yes
        ConnectTimeout 5
    '';
    knownHosts."[blahaj]:2222".publicKey =
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINoBlSHde7VOZLEZEj1zllNKcOghHkxR7s6tC9tmcOxj";
  };

  services.home-assistant.config = {
    shell_command = {
      blahaj_tv_mode_on = "${ssh} on";
      blahaj_tv_mode_off = "${ssh} off";
    };

    automation = [
      {
        alias = "Blahaj TV mode follows ${input}";
        # going back to the input cancels a pending switch to the desk
        mode = "restart";
        triggers = [
          {
            trigger = "state";
            entity_id = tv;
            attribute = "source";
            to = input;
            id = "on";
          }
          {
            trigger = "state";
            entity_id = tv;
            attribute = "source";
            from = input;
            id = "off";
          }
        ];
        actions = [
          {
            "if" = [
              {
                condition = "trigger";
                id = "on";
              }
            ];
            "then" = [ { action = "shell_command.blahaj_tv_mode_on"; } ];
            "else" = [
              # The source also goes away when a single poll of the TV (every
              # 15s) fails or it drops off the network. Don't kill a running
              # game for that: sit out one more poll, and wait for the TV to
              # be reachable.
              { delay.seconds = 20; }
              { wait_template = "{{ states('${tv}') not in ['unavailable', 'unknown'] }}"; }
              {
                condition = "template";
                value_template = "{{ state_attr('${tv}', 'source') != '${input}' }}";
              }
              { action = "shell_command.blahaj_tv_mode_off"; }
            ];
          }
        ];
      }
    ];
  };
}
