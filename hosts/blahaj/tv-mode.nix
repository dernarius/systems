{
  config,
  pkgs,
  lib,
  ...
}:

let
  tvModePort = 2222;
  # Public halves of the keys allowed to toggle TV mode (and nothing else).
  # `ssh-keygen -t ed25519 -f ~/.ssh/id_tv` on the device, paste the .pub here.
  tvModeKeys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKncNQOxKL95d3iR3t5yRhnmGP5XyvjmEEz1f1IFmzkk phone-tv"
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFFbwH/WPJ7FkLZTRGIZMdbV5Zcy2veA2V4kVcrYUk6e root@assassin"
  ];
in
{
  environment.systemPackages = with pkgs; [
    (writeShellScriptBin "toggle-tv-mode" ''
      #/usr/bin/env zsh

      # fix headless
      export XDG_RUNTIME_DIR="/run/user/$(id -u)"
      export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"

      # Get current TTY
      CURRENT_TTY=$(cat /sys/class/tty/tty0/active | tr -dc '0-9')

      set_audio_default() {
        local search_name="$1"
        local node_id=$(wpctl status | grep -m 1 -i "$search_name" | awk -F'.' '{print $1}' | awk '{print $NF}')
        
        if [ -n "$node_id" ]; then
          wpctl set-default "$node_id"
          echo "Routed audio to $search_name (ID: $node_id)"
          return 0
        else
          echo "Warning: Could not find audio device '$search_name'"
          return 1
        fi
      }

      # the desk's default sink, by name (IDs change), to go back to afterwards
      DESK_SINK_FILE="$XDG_RUNTIME_DIR/tv-mode-desk-sink"

      # "on"/"off", as an argument or as the command sent over SSH, does nothing
      # if already there; anything else toggles
      MODE="''${1:-$SSH_ORIGINAL_COMMAND}"
      if [ "$CURRENT_TTY" -eq 1 ]; then CURRENT_MODE=off; else CURRENT_MODE=on; fi
      if [ "$MODE" = "$CURRENT_MODE" ]; then
        echo "TV mode is already $MODE"
        exit 0
      fi

      if [ "$CURRENT_TTY" -eq 1 ]; then
        echo "Switching to TV Mode..."
        ${pkgs.pulseaudio}/bin/pactl get-default-sink > "$DESK_SINK_FILE"
        pkill steam
        sleep 2 

        # Using absolute paths injected by Nix to perfectly match sudo rules
        sudo ${pkgs.systemd}/bin/systemctl start tv-session.service
        sudo ${pkgs.kbd}/bin/chvt 8

        while ! set_audio_default "Navi 48 HDMI/DP Audio Controller Digital Stereo (HDMI 3)"; do
          sleep 0.1
        done

      else
        echo "Switching to Desk Mode..."
        (
          sleep 1
          sudo ${pkgs.systemd}/bin/systemctl stop tv-session.service
          # speakers if there's nothing saved or that sink was unplugged
          ${pkgs.pulseaudio}/bin/pactl set-default-sink "$(cat "$DESK_SINK_FILE")" ||
            toggle-audio-output speakers
          sudo ${pkgs.kbd}/bin/chvt 1
          nohup steam > /dev/null 2>&1 &
        ) </dev/null >/dev/null 2>&1 & disown
      fi
    '')
  ];

  systemd.services.tv-session = {
    description = "Gamescope TV Session";
    # Ensure it doesn't conflict with a login prompt
    conflicts = [ "getty@tty8.service" ];

    serviceConfig = {
      User = "stk";
      PAMName = "login";
      TTYPath = "/dev/tty8";
      StandardInput = "tty";
      StandardOutput = "journal";
      StandardError = "journal";
      UtmpIdentifier = "tty8";
      UtmpMode = "user";
      Type = "simple";

      Environment = [
        "XDG_RUNTIME_DIR=/run/user/1000"
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"
        # DXVK (whose DXGI D3D12 games use too) hides HDR from games without
        # this, and Steam only sets it itself in Valve's own sessions.
        "DXVK_HDR=1"
      ];

      # The magic command. Adjust the -W and -H to your TV's resolution.
      # 4K120 with full chroma needs HDMI 2.1 (FRL), in amdgpu since Linux 7.4.
      # --adaptive-sync turns on VRR (48-120 Hz on this TV), and amdgpu only
      # signals ALLM (the TV's low-latency mode) while VRR is active.
      # HDR in games also needs the WSI layer (programs.gamescope.enableWsi below),
      # which only the configured Steam package has in its FHS environment.
      # -steamos3 is what Valve's own session passes; without it Big Picture seems
      # to lose track of its focus (no highlight on Play, dead on-screen keyboard).
      # You may need to verify the output name (-O) is exactly HDMI-A-1 using swaymsg -t get_outputs
      ExecStart = "${pkgs.gamescope}/bin/gamescope -e -W 3840 -H 2160 -r 120 --adaptive-sync --hdr-enabled -O HDMI-A-1 -- ${pkgs.libcap}/bin/capsh --caps= -- -c 'exec ${config.programs.steam.package}/bin/steam -steamos3 -gamepadui'";
      Restart = "no";
    };
  };

  programs.gamescope.enableWsi = true;

  security.sudo.extraRules = [
    {
      users = [ "stk" ];
      commands = [
        {
          command = "${pkgs.kbd}/bin/chvt";
          options = [ "NOPASSWD" ];
        }
        {
          command = "${pkgs.systemd}/bin/systemctl start tv-session.service";
          options = [ "NOPASSWD" ];
        }
        {
          command = "${pkgs.systemd}/bin/systemctl stop tv-session.service";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  # Remote toggle over SSH: a second sshd port whose only possible action is
  # toggle-tv-mode, as stk. Port 22 stays security-key-only (../common/yubikey.nix);
  # here a plain ed25519 key (phone, remote, Home Assistant...) is accepted, but
  # only from tvModeKeys: ~/.ssh/authorized_keys isn't read on this port, so
  # nothing stk can write gives a shell through it.
  #
  #   ssh -p 2222 -i ~/.ssh/id_tv stk@blahaj [on|off]
  services.openssh.ports = [
    22
    tvModePort
  ];
  services.openssh.extraConfig = ''
    Match LocalPort ${toString tvModePort}
      AuthorizedKeysFile /etc/ssh/tv-mode-keys
      PubkeyAcceptedAlgorithms ssh-ed25519
      ForceCommand /run/current-system/sw/bin/toggle-tv-mode
      PermitTTY no
      AllowTcpForwarding no
      AllowStreamLocalForwarding no
      AllowAgentForwarding no
      X11Forwarding no
      PermitTunnel no
      PermitUserRC no
  '';
  # mode makes this a real file instead of a /nix/store symlink: sshd's
  # StrictModes rejects key files under the group-writable /nix/store.
  environment.etc."ssh/tv-mode-keys" = {
    mode = "0444";
    text = lib.concatMapStrings (
      key: "restrict,command=\"/run/current-system/sw/bin/toggle-tv-mode\" ${key}\n"
    ) tvModeKeys;
  };
}
