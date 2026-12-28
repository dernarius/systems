# Orange Pi Zero3 (1 GB) at the other site: offsite copy of girlboss's
# restic repos (./pull.nix) on a USB SSD. Plain nixpkgs, aarch64; no
# ../common (that one assumes an x86 EFI desktop-ish machine), only
# yubikey.nix. Reached over tailscale; deployed like assassin with
# `just deploy offshore` (built on a desktop through binfmt emulation).
{ inputs, ... }:

{
  imports = [
    # sshd + security-key logins for stk, run0 over SSH
    ../common/yubikey.nix
    ../common/signing.nix
    inputs.disko.nixosModules.disko
    ./board.nix
    ./disko.nix
    ./pull.nix
  ];

  networking.hostName = "offshore";
  networking.networkmanager.enable = true;
  time.timeZone = "Europe/Vilnius";

  # no password: in over SSH with the YubiKey (../common/yubikey.nix), then
  # run0, which skips authentication in a remote session
  users.users.stk = {
    isNormalUser = true;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
  };

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    # `just deploy` copies unsigned, locally built paths in as stk; wheel
    # already gets root through run0
    trusted-users = [ "@wheel" ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # 1 GB of RAM and no swap partition
  zramSwap.enable = true;

  # `tailscale up` once after the install; turn off key expiry for this
  # machine in the admin console, nobody will be there to log it back in
  services.tailscale.enable = true;

  system.stateVersion = "26.11"; # Did you read the comment?
}
