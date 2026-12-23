host := `hostname`

root := "run0"

# list recipes
default:
    @just --list --unsorted

# flakes only see files git knows about
[private]
stage:
    git add -A

### everyday

# rebuild and switch this machine
switch: stage
    {{ root }} nixos-rebuild switch --flake .#{{ host }}

# rebuild and switch this machine, reinstall booloader
switch-w-bootloader: stage
    {{ root }} nixos-rebuild switch --flake .#{{ host }} --install-bootloader

# rebuild and activate on next boot only
boot: stage
    {{ root }} nixos-rebuild boot --flake .#{{ host }}

# activate without making it the boot default (reboot to undo)
test: stage
    {{ root }} nixos-rebuild test --flake .#{{ host }}

# build a host without activating and show what would change
diff target=host: stage
    nixos-rebuild build --flake .#{{ target }}
    nix store diff-closures /run/current-system ./result

# update all inputs (or just the named ones), switch, commit flake.lock
update *inputs: stage
    nix flake update {{ inputs }}
    -git commit -m "flake update" flake.lock

# roll back to the previous system generation
rollback:
    {{ root }} nixos-rebuild switch --rollback

# boot into the firmware setup on the next reboot (no reboot now; `false` cancels)
firmware on="true":
    {{ root }} bootctl reboot-to-firmware {{ on }}

# PCRs the boot-time TOTP is sealed to (see hosts/common/secure-boot.nix)
totp_pcrs := "0,2,7"

# create the TPM-sealed boot TOTP secret and show its QR code (once per machine)
totp-setup:
    #!/usr/bin/env bash
    set -euo pipefail
    read -rsp "tpm2-totp recovery password: " pw; echo
    {{ root }} tpm2-totp -p {{ totp_pcrs }} -b SHA256 -l "TPM2-TOTP {{ host }}" -P "$pw" generate

# re-seal the boot TOTP to the current PCR values (after a BIOS update etc.)
totp-reseal:
    #!/usr/bin/env bash
    set -euo pipefail
    read -rsp "tpm2-totp recovery password: " pw; echo
    {{ root }} tpm2-totp -p {{ totp_pcrs }} -b SHA256 -P "$pw" reseal

# show the current boot TOTP (compare with the authenticator app)
totp:
    {{ root }} tpm2-totp -t calculate

# evaluate every host
check: stage
    nix flake check

# format all nix files
fmt:
    nix fmt

# delete generations older than a week and collect garbage
gc:
    {{ root }} nix-collect-garbage --delete-older-than 7d
    nix-collect-garbage --delete-older-than 7d

# open a repl with this flake loaded
repl:
    nix repl .

### remote hosts

# build a host here (aarch64 through binfmt emulation for assassin), copy it over SSH and switch
deploy host target=("stk@" + host): stage
    nixos-rebuild switch --flake .#{{ host }} --target-host {{ target }} \
        --elevate run0 --no-reexec

# build offshore's one-off installer SD image (aarch64 through binfmt emulation)
offshore-installer: stage
    nix build .#packages.aarch64-linux.offshore-installer
    @ls -lh result/sd-image/

# build the Steam Deck, sign it with the pupa key and switch it over the LAN as updater
deploy-steamdeck target="updater@steamdeck.local": stage
    nix build .#nixosConfigurations.steamdeck.config.system.build.toplevel
    nix store sign --key-file <(gpg --decrypt ~/.ssh/nix.gpg) -r ./result
    nixos-rebuild switch --flake .#steamdeck --target-host {{ target }} --sudo

# build the Steam Deck's offline installer ISO (run `install-offline` on it)
steamdeck-installer: stage
    nix build .#packages.x86_64-linux.steamdeck-installer
    @ls -lh result/iso/

### reinstalling over SSH (nixos-anywhere + disko)

anywhere_version := "1.13.0"

# copy the state that lives only on a host's system drive to ~/stash/<host>
stash host:
    mkdir -p ~/stash/{{ host }}
    ssh {{ host }} 'run0 tar -C / -cpf - var/lib/tailscale home/stk' | tar -C ~/stash/{{ host }} -xpf -
    du -sh ~/stash/{{ host }}/*

# build a host and boot its disko layout in a VM, without touching the target
anywhere-test host: stage
    nix run github:nix-community/nixos-anywhere/{{ anywhere_version }} -- --flake .#{{ host }} --vm-test

# REINSTALL a host over SSH: WIPES the disks in its disko.nix (identity: ssh key; anything after goes to nixos-anywhere)
anywhere host target identity="" *args: stage
    #!/usr/bin/env bash
    set -euo pipefail
    read -rp "This wipes {{ host }}'s system disk at {{ target }}. Type the host name to go on: " ok
    [ "$ok" = "{{ host }}" ] || { echo "aborted"; exit 1; }
    read -rsp "new disk passphrase: " pw; echo
    read -rsp "again: " pw2; echo
    [ "$pw" = "$pw2" ] || { echo "passphrases differ"; exit 1; }
    extra=()
    # accept `identity=~/...` too and expand a quoted ~
    id="{{ identity }}"
    id="${id#identity=}"
    id="${id/#\~/$HOME}"
    if [ -n "$id" ]; then
        [ -r "$id" ] || { echo "can't read ssh key $id"; exit 1; }
        # nixos-anywhere copies the key and connects many times; unlock a
        # passphrase-protected key once in the agent instead of every time
        if ! ssh-keygen -y -P "" -f "$id" >/dev/null 2>&1; then
            ssh-add "$id"
        fi
        extra+=(-i "$id")
    fi
    if [ -d ~/stash/{{ host }} ]; then
        extra+=(--extra-files ~/stash/{{ host }} --chown /home/stk 1000:100)
    fi
    nix run github:nix-community/nixos-anywhere/{{ anywhere_version }} -- \
        --flake .#{{ host }} --target-host {{ target }} \
        --copy-host-keys \
        --disk-encryption-keys /tmp/luks.key <(printf '%s' "$pw") \
        "${extra[@]}" {{ args }}

### backups

# start a backup now
backup:
    systemctl --user start restic-backups-girlboss

# follow the backup log
backup-log:
    journalctl --user -u restic-backups-girlboss -f

# list this host's snapshots
backup-status:
    restic-girlboss snapshots

# restore this host's latest snapshot into a directory
restore dest=(env("HOME") / "restore"):
    restic-girlboss restore latest --target {{ dest }}

# drop a host's old snapshots, on girlboss (the clients are append-only); asks for its repo password
backup-prune from=host:
    ssh -t girlboss run0 -u restic restic --no-cache -r /mnt/newtent/restic/{{ from }} \
        forget --prune --keep-hourly 48 --keep-daily 14 --keep-weekly 8 --keep-monthly 24
