# toggle-audio-output: switch the default sink between the speakers (JCally
# JM6 Pro II DAC) and the headphones (Fractal Scape dongle), with a rofi entry.
# Home-manager module.
{ pkgs, ... }:

let
  # Sink-name prefixes; the suffix (-00 vs -00.2, serials) isn't stable.
  speakersSink = "alsa_output.usb-Synaptics_JM6PRO_2-";
  headphonesSink = "alsa_output.usb-Fractal_Fractal_Scape_Dongle_";

  toggleAudioOutput = pkgs.writeShellScriptBin "toggle-audio-output" ''
    set -euo pipefail

    # usable when launched from rofi/a keybind, where the session env is thin
    export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"

    pactl=${pkgs.pulseaudio}/bin/pactl
    notify=${pkgs.libnotify}/bin/notify-send

    sink() { $pactl list short sinks | cut -f2 | grep -m1 -F "$1" || true; }

    current=$($pactl get-default-sink || true)
    mode=''${1:-toggle}
    if [ "$mode" = toggle ]; then
      case "$current" in
        ${speakersSink}*) mode=headphones ;;
        *) mode=speakers ;;
      esac
    fi

    case "$mode" in
      speakers)   label=Speakers;   icon=audio-speakers;   target=$(sink ${speakersSink}) ;;
      headphones) label=Headphones; icon=audio-headphones; target=$(sink ${headphonesSink}) ;;
      status)
        case "$current" in
          ${speakersSink}*) echo Speakers ;;
          ${headphonesSink}*) echo Headphones ;;
          *) echo "Other ($current)" ;;
        esac
        exit 0 ;;
      *) echo "usage: toggle-audio-output [toggle|speakers|headphones|status]" >&2; exit 2 ;;
    esac

    if [ -z "$target" ]; then
      echo "$label not connected" >&2
      $notify -u critical -i "$icon" "Audio output" "$label not connected" || true
      exit 1
    fi

    $pactl set-default-sink "$target"
    # Move whatever is already playing, so the switch is immediate.
    $pactl list short sink-inputs | cut -f1 | while read -r stream; do
      $pactl move-sink-input "$stream" "$target" || true
    done
    $notify -t 5000 -i "$icon" "Audio output" "Switched to $label" || true
  '';

  toggleAudioOutputDesktop = pkgs.makeDesktopItem {
    name = "toggle-audio-output";
    desktopName = "Toggle Audio Output";
    comment = "Switch the default output between the speakers and headphones";
    exec = "${toggleAudioOutput}/bin/toggle-audio-output";
    icon = "audio-headphones";
    terminal = false;
    categories = [
      "AudioVideo"
      "Audio"
      "Settings"
    ];
    keywords = [
      "audio"
      "sound"
      "output"
      "sink"
      "speakers"
      "headphones"
      "dac"
      "toggle"
    ];
  };
in
{
  home.packages = [
    toggleAudioOutput
    toggleAudioOutputDesktop
  ];
}
