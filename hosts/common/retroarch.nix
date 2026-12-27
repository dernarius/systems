# RetroArch with cores for GBA, DS, PS1, PS2 and PSP.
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
{ pkgs, ... }:

let
  pcee2 = pkgs.callPackage ./pcee2.nix { };
in
{
  environment.systemPackages = [
    (pkgs.wrapRetroArch {
      cores = with pkgs.libretro; [
        mgba # GBA
        melondsds # DS, has its own BIOS replacement
        beetle-psx-hw # PS1, the same core as on Android
        pcee2 # PS2, the same core as on Android
        ppsspp # PSP
      ];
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
    })
  ];
}
