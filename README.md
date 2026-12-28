# systems

One flake for every machine, with home-manager running as a NixOS module so a
single `nixos-rebuild` updates the system and `~` together. Desktops are built
with `mkDesktop` (common + desktop + home-manager), headless machines with
`mkHost` (common only).

```
flake.nix
justfile             every command below; `just` lists them
hosts/
  common/            NixOS settings every machine needs (boot, nix, user, docker,
                     tailscale, avahi, ...)
    desktop.nix      graphical machines only: greetd, swayfx, pipewire,
                     bluetooth, keyd, thunar, beep (pcspkr), steam (gaming.nix),
                     RetroArch and Skrynia (retroarch.nix)
    secure-boot.nix  lanzaboote + boot TOTP, imported per host
    serial-totp.nix  boot TOTP as text lines on a serial/USB-serial port (headless)
    yubikey.nix      sshd + keys, hyprlock/run0 by touch, run0 over SSH
    signing.nix      trust builds signed with the pupa key (`just deploy`)
  gnocchi/           ThinkPad: nixos-hardware, tlp, lid/upower, fprint, ollama-vulkan (disabled, broken build)
    home.nix         laptop-only home bits: kanshi, batsignal, touchpad, battery
  blahaj/            desktop: AMD, xpadneo, ratbagd, sshd, ollama-rocm, TV mode
    home.nix         desktop-only home bits: kanshi monitors, amdgpu_top, piper
    audio-toggle.nix toggle-audio-output between speakers and headphones
  girlboss/          headless NAS: ZFS pool `newtent`, docker compose services,
                     dnsmasq for tailscale; no desktop, no home-manager
    disko.nix        system SSD layout: ESP, random-key swap, LUKS ext4 root
    restic-server.nix append-only restic rest-server the desktops back up to
    offshore-share.nix read-only rsync module offshore pulls the repos from
  assassin/          Raspberry Pi 5 (nixos-raspberrypi): Home Assistant; no
                     ../common, only yubikey.nix and signing.nix; built on a desktop and
                     pushed with `just deploy`
    disko.nix        NVMe layout: firmware partition + ext4 root
    home-assistant.nix HA + the bravia custom component; rooms/ hold the
                     scenes and STYRBAR remote automations
    tv-mode.nix      blahaj's TV mode follows the TV's HDMI 4 input, over SSH
    backup.nix       nightly restic of /var/lib/hass to girlboss
  offshore/          Orange Pi Zero3 (1 GB) at the other site: offsite copy of
                     girlboss's restic repos on a USB SSD; plain nixpkgs, no
                     ../common, only yubikey.nix and signing.nix; pushed with `just deploy`
    board.nix        U-Boot in SPI flash, extlinux, USB root, `flash-uboot`
    disko.nix        SSD layout: ext4 /boot + btrfs (@root, @nix, @backup)
    pull.nix         nightly rsync pull from girlboss + btrbk snapshots
    installer.nix    one-off installer SD image (`just offshore-installer`)
  smelly/            Steam Deck (Jovian-NixOS, nixpkgs-unstable): gamescope Steam
                     session + Plasma, decky-loader; from ../common only
                     yubikey.nix, signing.nix and retroarch.nix; pushed with `just deploy`
    disko.nix        NVMe layout: ESP + ext4 root
    installer.nix    offline installer ISO (`just smelly-installer`)

home/
  default.nix        the full home config: core + packages + backup
  core.nix           the desktop core (also what the installer gets)
    sway.nix         ~/.config/sway/config, swayidle, the tools sway calls
    status.nix       i3status + swaybar
    alacritty.nix rofi.nix hyprlock.nix
    wallpaper.jpg
  packages.nix       apps, dev tools, games, firefox
  lazy.nix           launchers that build an app on first run (modrinth-app)
  backup.nix         restic user service/timer to girlboss
```

## Everyday

```sh
just switch          # rebuild + switch this machine
just diff            # build and show what would change, without switching
just update          # nix flake update, switch, commit flake.lock
just rollback
```

`flake.lock` is shared, so update on one machine, push, and on the other
`git pull && just switch`. Flakes only see files git knows about; the recipes
`git add -A` first.

greetd logs straight into sway and hyprlock starts with it, so the lock
screen is the login screen.

## Apps built on first launch

`modrinth-app` is unfree, so it's never in the binary cache and would be
compiled on every machine with every update. Instead it's wrapped with
`home/lazy.nix`: rebuilds skip it, and the first launch after an update
builds it (with a notification) and keeps it under `~/.local/state/lazy`.
The build log is next to it. Any other heavy package can be wrapped the
same way in `home/packages.nix`.

## YubiKey

The key is FIDO2-only (no PIV/OpenPGP), so everything goes through FIDO2
(`hosts/common/yubikey.nix`):

- **SSH**: sshd on every machine accepts only security-key (`sk-*`) keys, no
  passwords. Each workstation has its own `~/.ssh/id_ed25519_sk` (a handle,
  useless without the YubiKey); the public halves are in `sshKeys`. gnocchi's
  sshd listens on tailscale only.
- **run0**: no prompt in an SSH session (logind `Remote=yes`, which only
  sshd creates, and sshd only lets the YubiKey in). Locally, touch the key
  (or type the password without it); same for GUI polkit prompts.
- **sudo**: always the password.
- **hyprlock**: touch the key instead of typing. While the key is plugged
  in, hyprlock waits for the touch first (~30s, or until it's pulled out)
  before taking a password. One credential for every machine, in `u2fKeys`.
- **keyring** (thunar's saved share passwords etc.): a second touch at login,
  after hyprlock, when the notification asks for it (`home/keyring.nix`). The
  key derives the keyring's password. Set up once per machine with
  `keyring-yubikey enroll`; it prints that password as a fallback, for
  keepass. Missed the touch: `keyring-yubikey unlock`.

New workstation (or a replacement key), on that machine:

```sh
ssh-keygen -t ed25519-sk -N "" -C "stk@$(hostname) (yubikey)"   # touch
# add ~/.ssh/id_ed25519_sk.pub to sshKeys, switch every machine
```

and in `~/.ssh/config`:

```
Host girlboss blahaj gnocchi assassin offshore
	User "stk"
	IdentityFile ~/.ssh/id_ed25519_sk
	IdentitiesOnly yes
```

A new YubiKey also needs a new hyprlock line:
`pamu2fcfg -u stk -o pam://stk -i pam://stk` goes into `u2fKeys` (one line
per key; append `:<keyHandle>,...` from a second key to the same `stk:` line).

There is no PIN on the key, so it's touch-only: whoever holds the YubiKey
and a workstation's handle file gets in. `ykman fido access change-pin` and
`ssh-keygen -O verify-required` (plus `pamu2fcfg -N`) would add a PIN.

## assassin (Raspberry Pi, Home Assistant)

Built from nixos-raspberrypi's `nixosSystem` on that flake's own nixpkgs pin
(prebuilt kernels in nixos-raspberrypi.cachix.org), so it skips
`hosts/common`, which assumes an x86 EFI machine; it only takes `yubikey.nix`.
Home Assistant itself comes from `nixpkgs-unstable`. Integrations added in the
UI live in `/var/lib/hass`, not in the repo.

```sh
just deploy assassin    # build here, copy to the Pi, switch via run0
```

The Pi never builds anything: the desktops build aarch64 through binfmt
emulation (`boot.binfmt.emulatedSystems` in `hosts/common/desktop.nix`),
mostly just fetching from the caches, and `nixos-rebuild --target-host` copies
the closure over. stk is a trusted user on the Pi so it can import those
unsigned paths; the activation runs through run0, which skips authentication
in an SSH session, as on every other host.

## Reinstalling girlboss (nixos-anywhere)

girlboss is installed over SSH: nixos-anywhere kexecs it into an installer
in RAM, disko wipes and partitions the system SSD from
`hosts/girlboss/disko.nix`, then NixOS is installed from this flake. The ZFS
pool drives aren't in the disko config and are never touched.

```sh
just anywhere-test girlboss          # build it, check disko's layout in a VM
# on girlboss: stop the compose stack, then `run0 zpool export newtent`
just stash girlboss                  # tailscale state + ~stk -> ~/stash/girlboss
just anywhere girlboss stk@192.168.88.247
```

- Use the LAN IP: after kexec there's no tailscale and no MagicDNS.
- `anywhere` asks for the new LUKS passphrase, keeps the SSH host keys
  (`--copy-host-keys`) and copies `~/stash/<host>` into the new system.
- If the installer sees the TPM, a TPM2 slot (PCR 7) is enrolled next to the
  passphrase, so the box reboots unattended. Without one, the first boot
  waits for the passphrase on a keyboard.
- Anything else on the old system drive is gone: check the docker volumes
  (`docker volume ls`) before.

After the YubiKey arrives:
`systemd-cryptenroll --fido2-device=auto /dev/disk/by-partlabel/disk-system-root`
and `--wipe-slot=tpm2` if the TPM slot should go. Turning on Secure Boot
changes PCR 7: unlock with the passphrase once, then re-enroll the TPM with
`--wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7`.

## Backups

restic backs `~` up every 2 hours (user timer) to the rest-server on
girlboss, over tailscale. assassin has no home-manager and backs up
`/var/lib/hass` instead, nightly, from a system service
(`hosts/assassin/backup.nix`) that stops Home Assistant for the snapshot; its
two files are under `/root/.config/restic/`. Everything home-manager writes into `~` is
excluded automatically, since it's rebuilt from this repo. The server is
append-only: clients can't delete snapshots, so old ones are pruned on
girlboss with `just backup-prune <host>`.

Each host needs two files, copies of which are in keepass:

```
~/.config/restic/password   repository password
~/.config/restic/env        RESTIC_REST_USERNAME=<host>
                            RESTIC_REST_PASSWORD=<rest-server login>
```

The logins' bcrypt hashes are in `hosts/girlboss/restic-server.nix`; for a
new host, add one with `htpasswd -nB <host>`. The repo is created on the
first run.

```sh
just backup / backup-log / backup-status
just restore [dest]            # into ~/restore by default
just backup-prune [host]
restic-girlboss ...            # restic with this host's repo and credentials
```

## WebDAV and SFTP (girlboss)

`/mnt/newtent/library` and `/mnt/newtent/torrents`, read-write, tailnet only
(`hosts/girlboss/file-share.nix`), user `stk`, one password for both:

```
http://qunty.fyi:9800/
sftp -P 2022 stk@qunty.fyi
```

The password isn't in the repo (copy in keepass):

```
girlboss: /etc/webdav.env                  WEBDAV_PASSWORD=<password>   (root, 0600)
```

## offshore (offsite backups)

An Orange Pi Zero3 with a USB SSD at the other site keeps a copy of
girlboss's restic repos (`hosts/offshore/pull.nix`). It **pulls**: nightly,
rsync mirrors `/mnt/newtent/restic` from a read-only rsync module on girlboss
(`hosts/girlboss/offshore-share.nix`, tailnet only), and after each sync that
finished, btrbk takes a read-only snapshot (kept 14 days, 8 weeks, 12
months). girlboss has no way to log in to offshore, so a compromised girlboss
can't delete the offsite copy. The repos stay restic-encrypted and no restic
password goes there; to test a restore, point a client's restic at a
snapshot copied off the box.

Two files, not in the repo, holding the same password (copy in keepass):

```
girlboss: /etc/rsyncd.secrets              offshore:<password>   (root, 0600)
offshore: /etc/offshore/rsync-password     <password>            (root, 0600)
```

```sh
just deploy offshore                       # like assassin: built here, binfmt
ssh offshore systemctl status offshore-pull btrbk-offshore
ssh offshore run0 btrbk -c /etc/btrbk/offshore.conf list snapshots
```

Nothing alerts on a failed pull: check `offshore-pull` now and then.

### Installing offshore

The boot ROM can't boot from USB, so U-Boot goes into the board's SPI flash
and boots the SSD from there. A microSD card is needed once, for the
installer:

```sh
just offshore-installer                    # result/sd-image/*.img, with U-Boot
run0 dd if=result/sd-image/nixos-image-sd-card-*.img of=/dev/<card> bs=4M conv=fsync status=progress
```

Card, SSD, Ethernet in; power on. It comes up as `offshore-installer` on
DHCP with root SSH for the YubiKey handles. Then, with its LAN IP:

```sh
ssh root@<ip> flash-uboot                  # U-Boot into the SPI flash
nix run github:nix-community/nixos-anywhere/1.13.0 -- \
    --flake .#offshore --target-host root@<ip> \
    --phases disko,install --build-on local
ssh root@<ip> poweroff                     # then pull the card and power on
```

On the new system (`ssh stk@<ip>`):

- `run0 tailscale up`, then turn off key expiry for it in the admin console
- write `/etc/offshore/rsync-password`, and `/etc/rsyncd.secrets` on girlboss
- `run0 systemctl start offshore-pull` and follow it with `journalctl -fu
  offshore-pull`: do the first, full sync at home over the LAN, then take the
  box to the other site

U-Boot itself only changes with `flash-uboot`, never with a deploy.

## smelly (Steam Deck, Jovian)

Jovian-NixOS only tracks nixos-unstable, so the deck is built on
`nixpkgs-unstable` and only takes `yubikey.nix`, `signing.nix` and
`retroarch.nix` from `hosts/common`. Steam runs as `deck`; stk is for SSH, with the YubiKey. The
deck only accepts signed builds; `just deploy` signs every host's with the
`pupa` key (`~/.ssh/pupa-nix.key`):

```sh
just deploy smelly                      # over tailscale
just deploy smelly stk@smelly.local     # same LAN
```

Fresh install: `just smelly-installer`, boot `result/iso/*.iso` (Ventoy
or dd), run `install-offline`. It wipes the NVMe per
`hosts/smelly/disko.nix` and installs from the ISO's store, no network. Then
`run0 tailscale up` over SSH (`ssh stk@smelly.local`).

## Migrating from the old `~/.config` repos

The old repos were checked out *as* `~/.config`. home-manager now owns
`sway`, `alacritty`, `rofi`, `hypr`, `i3status` and `kanshi` there, so the repo
has to move out. On each machine:

```sh
# 1. turn the nvim submodule into a standalone clone so it survives step 2
cd ~/.config
rm nvim/.git
mv .git/modules/nvim nvim/.git
git -C nvim config --unset core.worktree

# 2. retire the old repo (keep it around until you're happy)
mv ~/.config/.git ~/old-config-git

# 3. clone this repo somewhere outside ~/.config and switch
git clone <this repo> ~/systems
cd ~/systems && just switch
```

Any old file in the way gets renamed to `*.hm-bak` rather than blocking the
switch; delete those once everything looks right.

nvim is deliberately left unmanaged: `~/.config/nvim` stays a plain clone of
`dernarius/nvchad-starter`.
