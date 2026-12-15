# Orange Pi Zero3 (Allwinner H618, 1 GB): mainline kernel and U-Boot, no
# vendor bits. Shared by the host and its installer SD image (./installer.nix).
#
# Boot chain: the boot ROM tries the microSD slot first, then the 16 MB SPI
# NOR flash. U-Boot lives in the SPI flash (`flash-uboot`, once, from the
# installer); its standard boot tries microSD, then USB, and finds
# extlinux.conf on the SSD's /boot partition. With no card in the slot the
# box boots straight from the USB SSD.
{ lib, pkgs, ... }:

let
  uboot = pkgs.ubootOrangePiZero3;

  # Write U-Boot (SPL included) to the SPI flash. Only needed once, or to
  # update U-Boot itself: NixOS generations never touch it.
  flash-uboot = pkgs.writeShellApplication {
    name = "flash-uboot";
    runtimeInputs = [
      pkgs.mtdutils
      pkgs.kmod
    ];
    text = ''
      if [ ! -e /dev/mtd0 ]; then
        modprobe spi-sun6i || true
        sleep 1
      fi
      [ -e /dev/mtd0 ] || { echo "no /dev/mtd0: SPI flash not found" >&2; exit 1; }
      cat /proc/mtd
      flashcp -v ${uboot}/u-boot-sunxi-with-spl.bin /dev/mtd0
    '';
  };
in
{
  nixpkgs.hostPlatform = "aarch64-linux";

  boot.loader.grub.enable = false;
  boot.loader.generic-extlinux-compatible = {
    enable = true;
    configurationLimit = 5;
  };
  # U-Boot's own default (fdtfile) is the same file; stated here so extlinux
  # points at it explicitly
  hardware.deviceTree.name = "allwinner/sun50i-h618-orangepi-zero3.dtb";

  # UART0 on the 3-pin debug header
  boot.kernelParams = [ "console=ttyS0,115200n8" ];

  # the root filesystem sits behind the only USB-A port (USB 2.0, EHCI/OHCI)
  boot.initrd.availableKernelModules = [
    "ehci_platform"
    "ohci_platform"
    "phy_sun4i_usb"
    "usb_storage"
    "uas"
    "sd_mod"
  ];

  environment.systemPackages = [ flash-uboot ];

  # no battery-backed RTC: the clock starts wrong until NTP fixes it
  services.timesyncd.enable = lib.mkDefault true;
}
