# RetroArch with cores for GBA, DS, PS1, PS2 and PSP, and Skrynia to download
# games from the NAS.
#
# Installed system-wide rather than through home-manager, so that it has the
# same path as the other emulators in Steam's shortcuts, one that survives
# updates: /run/current-system/sw/bin/retroarch. Straight into a game:
#   retroarch -f -L <core> <rom>
# with <core> one of mgba, melondsds, mednafen_psx_hw, pcee2, ppsspp.
#
# system/ (BIOS files, PPSSPP's data) and saves come from the NAS through
# RetroArch's own cloud sync, so nothing in ~/.config/retroarch is managed
# here: it writes through symlinks, and can't update files in the store.
{
  inputs,
  lib,
  pkgs,
  ...
}:

let
  pcee2 = pkgs.callPackage ./pcee2.nix { };

  # Steam Input's virtual pad, which is what any controller looks like when
  # RetroArch is started from Steam. It's an Xbox 360 pad under Valve's ids,
  # and those have no profile.
  autoconfig = pkgs.runCommand "retroarch-autoconfig-steam" { } ''
    cp -r --no-preserve=mode ${pkgs.retroarch-joypad-autoconfig}/share/libretro/autoconfig $out
    sed -e 's/^input_device = .*/input_device = "Microsoft X-Box 360 pad 0"/' \
        -e 's/^input_vendor_id = .*/input_vendor_id = "10462"/' \
        -e 's/^input_product_id = .*/input_product_id = "4607"/' \
        "$out/udev/Microsoft X-Box 360 pad.cfg" > "$out/udev/Steam Virtual Gamepad.cfg"
    grep -q '^input_vendor_id = "10462"' "$out/udev/Steam Virtual Gamepad.cfg"
    grep -q '^input_product_id = "4607"' "$out/udev/Steam Virtual Gamepad.cfg"
  '';

  retroarch = pkgs.wrapRetroArch {
    cores = with pkgs.libretro; [
      mgba # GBA
      melondsds # DS, has its own BIOS replacement
      beetle-psx-hw # PS1, the same core as on Android
      pcee2 # PS2, the same core as on Android
      ppsspp # PSP
    ];
    settings.joypad_autoconfig_dir = "${autoconfig}";
    # nixpkgs' core info doesn't know pcee2: without it RetroArch has no
    # name or file types for the core
    settings.libretro_info_path = "${
      pkgs.symlinkJoin {
        name = "libretro-core-info-pcee2";
        paths = [
          pcee2
          pkgs.libretro-core-info
        ];
      }
    }/share/retroarch/cores";
  };

  # Steam can't tell when a Wayland window has focus, so it would leave the
  # controller on its desktop layout (A is Enter etc.). As an X11 window
  # RetroArch gets its own layout, and the overlay.
  fromSteam = pkgs.writeShellScriptBin "retroarch" ''
    if [ -n "''${SteamGameId-}" ]; then
      unset WAYLAND_DISPLAY
    fi
    exec ${lib.getExe retroarch} "$@"
  '';
in
{
  environment.systemPackages = [
    retroarch
    # in front of the plain one
    (lib.hiPrio fromSteam)
    # set up in the app: its config has the WebDAV password in plain text
    inputs.skrynia.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  # The Keychron receiver says it's a gamepad too, and games then give it
  # player 1. The keyboard and mouse are separate devices, so they still work.
  services.udev.extraRules = ''
    SUBSYSTEM=="input", ENV{ID_INPUT_JOYSTICK}=="1", ATTRS{idVendor}=="3434", ATTRS{idProduct}=="d026", ENV{ID_INPUT_JOYSTICK}=""
  '';
}
