# Offline installer ISO for the Steam Deck: the minimal NixOS ISO with the
# whole steamdeck system already in its store. Boot it (Ventoy or a plain USB
# stick) and run `install-offline`: it WIPES the NVMe per ./disko.nix and
# installs without touching the network. `just steamdeck-installer` builds it.
{
  inputs,
  modulesPath,
  pkgs,
  steamdeck,
  ...
}:

let
  disko = inputs.disko.packages.${pkgs.stdenv.hostPlatform.system}.disko;
in
{
  imports = [ "${modulesPath}/installer/cd-dvd/installation-cd-minimal.nix" ];

  environment.etc."disk-config.nix".source = ./disko.nix;

  environment.systemPackages = [
    steamdeck
    disko
  ];

  environment.interactiveShellInit = ''
    install-offline() {
      echo "1. DESTROYING, formatting and mounting disks..."
      sudo ${disko}/bin/disko --mode destroy,format,mount /etc/disk-config.nix

      echo "2. Installing the system from the ISO's store..."
      sudo nixos-install --system ${steamdeck} --root /mnt --no-root-passwd

      echo "3. Done, unmounting..."
      sudo umount -R /mnt
      echo "Type 'reboot' to start the Steam Deck."
    }
  '';

  services.getty.autologinUser = "nixos";
}
