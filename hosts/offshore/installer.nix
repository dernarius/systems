# One-off installer SD card for offshore: the stock aarch64 NixOS installer
# with U-Boot written in front of the first partition, the Zero3 board
# module, and root SSH with the YubiKey handles. Used once to flash U-Boot
# into the SPI flash and run nixos-anywhere onto the USB SSD; the card comes
# out afterwards. `just offshore-installer` builds it.
{
  lib,
  modulesPath,
  pkgs,
  sshKeys,
  ...
}:

{
  imports = [
    "${modulesPath}/installer/sd-card/sd-image-aarch64-installer.nix"
    ./board.nix
  ];

  # zstd under binfmt emulation is slow, and dd wants the raw image anyway
  sdImage.compressImage = false;
  # the boot ROM loads the SPL from 8 KiB into the card; the first partition
  # starts at 8 MiB, so U-Boot fits in between
  sdImage.postBuildCommands = ''
    dd if=${pkgs.ubootOrangePiZero3}/u-boot-sunxi-with-spl.bin of=$img bs=1024 seek=8 conv=notrunc
  '';

  networking.hostName = "offshore-installer";
  users.users.root.openssh.authorizedKeys.keys = sshKeys;
  services.openssh.settings.PermitRootLogin = lib.mkForce "prohibit-password";
}
