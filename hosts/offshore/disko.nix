# USB SSD layout (Intenso 256 GB in a JMicron JMS578 enclosure), applied by
# nixos-anywhere from the installer SD card (see the README).
#
#   1G   ext4   /boot   U-Boot reads extlinux.conf, kernels and initrds here
#   rest btrfs          @root -> /, @nix -> /nix, @backup -> /srv/backup
#
# No LUKS: the box has no TPM and must come back by itself after a power cut
# at the other site. What's on it is restic ciphertext, girlboss's read-only
# rsync password and the tailscale node key (revoke it if the box is lost).
{
  disko.devices.disk.ssd = {
    type = "disk";
    # the enclosure's serial; the same on any machine it's plugged into
    device = "/dev/disk/by-id/usb-JMicron_Tech_1832607001003869-0:0";
    content = {
      type = "gpt";
      partitions = {
        boot = {
          size = "1G";
          # "legacy BIOS bootable": U-Boot's distro boot scans the partitions
          # flagged this way first
          attributes = [ 2 ];
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/boot";
          };
        };
        root = {
          size = "100%";
          content = {
            type = "btrfs";
            extraArgs = [ "-f" ];
            subvolumes = {
              "@root" = {
                mountpoint = "/";
                mountOptions = [
                  "compress=zstd:1"
                  "noatime"
                ];
              };
              "@nix" = {
                mountpoint = "/nix";
                mountOptions = [
                  "compress=zstd:1"
                  "noatime"
                ];
              };
              # restic packs are encrypted, so compressing them is wasted CPU
              "@backup" = {
                mountpoint = "/srv/backup";
                mountOptions = [ "noatime" ];
              };
            };
          };
        };
      };
    };
  };
}
