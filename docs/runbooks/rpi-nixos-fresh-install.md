# Raspberry Pi NixOS Fresh-Install Runbook (Headless)

This runbook takes a blank microSD card (or USB SSD) for a Raspberry Pi 4 Model B (`apollo` or `atlas`) to a working NixOS installation built from this repository's flake — **completely headless** (no monitor, mini-HDMI cable, or keyboard required). Images are built natively on GitHub Actions (`ubuntu-24.04-arm`) so neither Pi ever evaluates flakes or compiles packages locally.

## When to use this runbook

Use this runbook when provisioning a Raspberry Pi 4B directly onto NixOS from a CI-built SD card image. Keep the previous DietPi SD card untouched as a physical rollback medium.

Do not use this runbook to convert a remote-only Pi (such as `atlas` before an on-site visit) in place.

## Done means

The installation is done when all of the following are true:

- The Pi boots headlessly from the newly flashed NixOS SD card and joins Tailscale automatically as `<host>` (`tag:server`).
- Tailscale SSH works (`ssh john@apollo`) without password auth.
- You have changed `john`'s initial password with `passwd` over SSH.
- `nix show-config | grep max-jobs` reports `max-jobs = 0`.
- `swapon --show` shows `/dev/zram0` active.
- Home Manager tools and `zsh` are active for `john`.
- Cockpit is reachable on port `9090`.
- GitHub Actions (`deploy-apollo`) pushes and activates `apollo` cleanly over Tailscale on every `main` commit.

Expected time: 30-45 minutes (including CI SD image build).

## Before you start

Gather these items before starting:

- A spare microSD card (keep the old DietPi SD card untouched as rollback). If reusing the existing SD card on `atlas`, follow [Pre-flash backup for `atlas` (single SD card)](#pre-flash-backup-for-atlas-single-sd-card) before flashing in P2.
- A local workstation with an SD card reader (and `zstd` + `dd` or Raspberry Pi Imager / Balena Etcher).
- Wired Ethernet (preferred) or your Wi-Fi SSID + password.
- Access to GitHub Actions for `john-s-lin/dotfiles` (web UI or `gh` CLI).
- Access to the Tailscale admin console (to configure `tag:ci` / `tag:server` ACLs, generate a one-time Tailscale auth key for first boot, and create a Tailscale OAuth client for GitHub Actions).

Host-specific facts used throughout:

| Fact | `apollo` | `atlas` |
| --- | --- | --- |
| hostDir | `apollo` | `atlas` |
| hostname | `apollo` | `atlas` |
| username | `john` | `john` |
| groups | `networkmanager`, `wheel` | `networkmanager`, `wheel` |
| shell | `zsh` | `zsh` |
| timezone | `America/Los_Angeles` | `America/Toronto` |
| system.stateVersion | `26.05` | `26.05` |

## Checkpoint map

| Phase | Goal | Checkpoint |
| --- | --- | --- |
| P0 | Configure Tailscale ACLs & GitHub Actions Secrets (one-time) | `tag:ci` / `tag:server` ACL saved; `TS_OAUTH_CLIENT_*` secrets set |
| P1 | Build and download the SD image from CI | `.img.zst` (or `.img`) artifact downloaded |
| P2 | Flash the new SD card and add headless drop-in files | `tailscale-authkey` (and optional `wifi.env`) placed on `FIRMWARE` |
| P3 | Power on headlessly, SSH in over Tailscale, change password | `ssh john@apollo` succeeds and `passwd` updated |
| P4 | Verify Pi guards (`max-jobs`, `zramSwap`, Cockpit) and reboot | All health checks pass after reboot |
| P5 | Verify GitHub Actions auto-deploy | `Deploy (apollo)` job succeeds on `ubuntu-24.04-arm` |

## Pre-flash backup for `atlas` (single SD card)

If you are migrating `atlas` by reformatting its existing microSD card (no spare card for physical DietPi rollback), complete **P1** first so the new `atlas` image is downloaded and checksum-verified on `orion`, then back up and verify all stateful data before pulling the card:

1. **Stop Actual Budget on `dietpi@atlas`** so SQLite flushes WAL files cleanly (`dietpi` is in the `docker` group, so `sudo` is not needed):

   ```bash
   ssh dietpi@atlas 'docker stop actual-server-actual_server-1'
   ```

2. **Copy stateful files from `atlas` to `orion`** (all files below are world-readable `644`):
   - **Actual Budget** (`/home/dietpi/docker_apps/actual-server/actual-data/{server-files,user-files}`): `account.sqlite`, `group-*.sqlite`, and `file-*.blob`.
   - **Other Docker service state** (`/home/dietpi/code/<app>/{cache,config}`): cached JSON and local config files.

   ```bash
   mkdir -p ~/atlas-migration-backup/{actual,docker-cache}
   rsync -avz dietpi@atlas:/home/dietpi/docker_apps/actual-server/actual-data/{server-files,user-files} \
     ~/atlas-migration-backup/actual/
   rsync -avz dietpi@atlas:/home/dietpi/code/<app>/{cache,config} \
     ~/atlas-migration-backup/docker-cache/
   ```

3. **Verify integrity locally on `orion`**:

   ```bash
   find ~/atlas-migration-backup/actual -name '*.sqlite' -exec sh -c \
     'echo "=== $1 ==="; sqlite3 "$1" "PRAGMA integrity_check;"' _ {} \;
   find ~/atlas-migration-backup/docker-cache -name '*.json' -exec sh -c \
     'jq empty "$1" && echo "OK: $1"' _ {} \;
   ```

   Confirm every SQLite database prints `ok` and every JSON file prints `OK`.

4. **Upload a second copy from `orion` via `rclone`** (`OneDrive:` or `GDrive:`) so `orion` is not a single point of failure while the SD card is wiped:

   ```bash
   tar -czf ~/atlas-migration-backup.tar.gz -C ~/atlas-migration-backup .
   rclone copy ~/atlas-migration-backup.tar.gz OneDrive:backups/atlas-migration/
   rclone check ~/atlas-migration-backup.tar.gz OneDrive:backups/atlas-migration/
   ```

   *(Substitute `GDrive:` if preferred; consider encrypting the archive with `age` or `gpg` before uploading since it contains financial data.)*

5. **Power off `atlas` and prepare for P2**:
   - Shut down cleanly (`ssh dietpi@atlas 'sudo poweroff'`) and move the SD card to `orion`.
   - Remove the old DietPi `atlas` machine from the Tailscale Admin Console before booting the NixOS card so Tailscale does not register the new host as `atlas-1`.
   - In **P2**, also write `/Volumes/FIRMWARE/authorized_keys` as a LAN SSH fallback (`ssh john@atlas.local`), which is especially important without a spare rollback card.

> **Actual Budget destination:** `hosts/atlas/configuration.nix` does not run Actual Budget. Keep the verified `actual/{server-files,user-files}` backup on `orion` and your `rclone` remote, then restore it onto `apollo` (`/var/lib/actual`) once `apollo` is online as a NixOS host (see [Actual Budget on `apollo`](#actual-budget-on-apollo-https-via-tailscale-serve)).

## Phases

### P0: Configure Tailscale ACLs & GitHub Actions Secrets (one-time)

Do this once before generating your first-boot Tailscale auth key so `tag:server` and `tag:ci` already exist:

1. **Tailscale Access Controls** (Tailscale Admin Console -> **Access controls**): add `tag:ci` and `tag:server` under `tagOwners`, allow `tag:ci` -> `tag:server:22` in `acls`, and allow Tailscale SSH in `ssh`:

   ```json
   {
     "tagOwners": {
       "tag:ci":  ["autogroup:admin"],
       "tag:server": ["autogroup:admin"]
     },
     "acls": [
       { "action": "accept", "src": ["tag:ci"], "dst": ["tag:server:22"] }
     ],
     "ssh": [
       {
         "action": "accept",
         "src": ["autogroup:admin"],
         "dst": ["tag:server"],
         "users": ["john", "root"]
       },
       {
         "action": "accept",
         "src": ["tag:ci"],
         "dst": ["tag:server"],
         "users": ["root"]
       }
     ]
   }
   ```

2. **Tailscale OAuth client** (Tailscale Admin Console -> **Settings** -> **OAuth clients** -> **Generate OAuth client**):
   - Grant **`Devices: Core` (Write)** scoped to **`tag:ci`**.
   - Copy the Client ID and Client Secret.

3. **Add GitHub Actions Repository Secrets** (via [Settings -> Secrets -> Actions](https://github.com/john-s-lin/dotfiles/settings/secrets/actions) or `gh` CLI from this repo):

   ```bash
   gh secret set TS_OAUTH_CLIENT_ID
   gh secret set TS_OAUTH_CLIENT_SECRET
   ```

**Checkpoint:** `gh secret list` shows `TS_OAUTH_CLIENT_ID` and `TS_OAUTH_CLIENT_SECRET`, and the Tailscale ACL saves without syntax errors.

**If it fails:** verify your Tailscale account is an admin (`autogroup:admin`) and that `tag:ci` / `tag:server` are listed in `tagOwners` before referencing them in `acls`/`ssh`.

### P1: Build and download the SD image from GitHub Actions

Trigger the `Raspberry Pi NixOS` workflow (`.github/workflows/rpi.yml`) for the target host (`apollo` or `atlas`) with `build_sd_image=true`:

```bash
gh workflow run rpi.yml -f host=apollo -f build_sd_image=true
```

Wait for the run to complete and download the artifact (retained for 7 days):

```bash
gh run list --workflow=rpi.yml --limit 5
gh run download <run-id> -n apollo-sd-image -D ./rpi-image
(cd ./rpi-image && shasum -a 256 -c *.sha256)
```

**Checkpoint:** `./rpi-image/` contains `apollo-rpi4-nixos-26.05-<short-sha>.img.zst` (and matching `.sha256`), and `shasum -a 256 -c` reports `OK`.

**If it fails:** inspect the workflow logs with `gh run view <run-id> --log-failed`. If `nix build --dry-run` showed unexpected source builds, confirm `nixos-raspberrypi` and `home-manager-rpi` are pinned to a cached release branch.

### P2: Flash the new SD card & drop headless bootstrap files

Set aside the old DietPi SD card untouched. Insert the **new** SD card into your workstation.

1. **Flash the image** with Raspberry Pi Imager (*Use Custom Image*), Balena Etcher, or `dd`:

   ```bash
   # Inspect disks first — double-check the target device!
   diskutil list           # macOS
   lsblk                   # Linux

   # Example (macOS — replace diskN with the SD card):
   diskutil unmountDisk /dev/diskN
   zstdcat ./rpi-image/*.img.zst | sudo dd of=/dev/rdiskN bs=4m status=progress
   ```

2. **Mount the FAT32 `FIRMWARE` partition** (unplug and replug the SD card reader if macOS doesn't auto-mount `/Volumes/FIRMWARE`):

   - **Tailscale auth key (required for headless first boot):** In Tailscale Admin Console -> **Settings** -> **Keys** -> **Generate auth key**, create a **one-time, non-ephemeral** key with tag **`tag:server`**, then write it to `/Volumes/FIRMWARE/tailscale-authkey`:

     ```bash
     printf '%s\n' 'tskey-auth-...' > /Volumes/FIRMWARE/tailscale-authkey
     ```

   - **Wi-Fi credentials (only if not using wired Ethernet):** Write `/Volumes/FIRMWARE/wifi.env`:

     ```bash
     cat > /Volumes/FIRMWARE/wifi.env <<'EOF'
     WIFI_SSID=YourNetworkName
     WIFI_PSK=YourWifiPassword
     EOF
     ```

   - *(Optional LAN SSH fallback)* Drop your public key(s) into `/Volumes/FIRMWARE/authorized_keys` if you also want direct LAN SSH via `ssh john@apollo.local` (Avahi mDNS is enabled).

   All drop-in files are automatically deleted from `/boot/firmware/` by the first-boot systemd units in `modules/server/rpi.nix` once applied.

3. **Eject the SD card safely:**

   ```bash
   diskutil eject /dev/diskN
   ```

**Checkpoint:** `/Volumes/FIRMWARE/tailscale-authkey` (and `wifi.env` if on Wi-Fi) were written and the card ejected cleanly.

**If it fails:** verify the SD card is not write-protected and re-run `diskutil list` to confirm the `FIRMWARE` partition is FAT32.

### P3: Headless first boot, SSH in, and set password

Insert the newly flashed SD card into `apollo`, plug in Ethernet (unless using `wifi.env`), and power on. On first boot, NixOS automatically grows the root partition (`boot.growPartition = true`), imports `wifi.env` (if present), joins Tailscale with `--ssh --hostname=apollo --advertise-tags=tag:server`, and deletes the drop-in files from `/boot/firmware/`.

Wait ~60–90 seconds, then verify `apollo` appears online on your tailnet and SSH in:

```bash
tailscale status | grep apollo
ssh john@apollo
```

Once logged in, immediately change `john`'s initial password (`changeme`):

```bash
passwd
```

**Checkpoint:** `ssh john@apollo` logs into a `zsh` shell over Tailscale SSH without prompting for a password, `passwd` succeeds, and `/boot/firmware/tailscale-authkey` has been deleted.

**If it fails:**
- Wait another 60 seconds (first boot resizes the ext4 partition and starts `tailscaled`).
- If `apollo` still doesn't appear in `tailscale status`, check whether it's on LAN via `ping -c1 apollo.local` (or your router's DHCP leases).
- If you forgot to plug in Ethernet before powering on, plug in Ethernet and power-cycle — `rpi-firstboot-tailscale` only deletes `tailscale-authkey` after `tailscale up` succeeds, so it will retry automatically.

### P4: Verify Pi guards and services

Run these checks over SSH on `apollo`:

```bash
nix show-config | grep '^max-jobs'
swapon --show
journalctl --disk-usage
systemctl is-active tailscaled cockpit.socket
ls /boot/firmware/tailscale-authkey /boot/firmware/wifi.env 2>/dev/null || echo "drop-ins cleaned up"
```

**Checkpoint:**

- `max-jobs = 0`
- `/dev/zram0` is listed by `swapon --show`
- `journalctl --disk-usage` stays within the 50M volatile cap
- `tailscaled` and `cockpit.socket` are active
- `drop-ins cleaned up` is printed

Reboot once (`sudo reboot`) and confirm `ssh john@apollo` comes back automatically after ~45 seconds.

### P5: Verify GitHub Actions auto-deploy

From your workstation, trigger a deploy-only run (no SD image rebuild) to confirm CI can push and activate `apollo` over Tailscale:

```bash
gh workflow run rpi.yml -f host=apollo -f build_sd_image=false -f deploy_apollo=true
gh run watch
```

**Checkpoint:** the `Deploy (apollo)` job connects to Tailscale, pings `apollo`, and completes `nixos-rebuild switch` with exit code 0. From this point on, every push to `main` builds on `ubuntu-24.04-arm` and updates `apollo` automatically.

**If it fails:** inspect `gh run view --log-failed`. Most first-time failures are either `tag:server` missing from `apollo` or the Tailscale `ssh` ACL not allowing `tag:ci` -> `tag:server` as `root`.

## Post-install workload setup (`apollo` & `atlas`)

Both hosts run Tailscale-only Pi-hole v6 (`modules/services/pihole.nix`, upstream `1.1.1.3`/`1.0.0.3`, web UI at `http://<host>:8080/admin`). Core `pihole.toml` settings are Nix-managed, while adlists, allow/deny rules, client groups, and blocking pauses can be edited directly in the web UI.

### Actual Budget on `apollo` (HTTPS via Tailscale Serve)

Actual Budget is configured on `apollo` (`hosts/apollo/configuration.nix`), not `atlas`. Once `apollo` is online as a NixOS host, migrate the Actual Budget data originally hosted on DietPi `atlas`:

1. Enable **HTTPS Certificates** once in Tailscale Admin Console -> **DNS**.
2. Restore `server-files/` and `user-files/` (either from the verified `~/atlas-migration-backup/actual/` backup staged on `orion` / `rclone` during the `atlas` single-SD-card migration, or directly from DietPi `atlas` after stopping `actual-server-actual_server-1`) into `/var/lib/actual/` on `apollo`, fix ownership, and start the service:

   ```bash
   rsync -avz ~/atlas-migration-backup/actual/{server-files,user-files} john@apollo:/tmp/actual-restore/
   # On apollo:
   sudo systemctl stop actual
   sudo cp -a /tmp/actual-restore/{server-files,user-files} /var/lib/actual/
   sudo chown -R actual:actual /var/lib/actual
   sudo systemctl start actual
   rm -rf /tmp/actual-restore
   ```

3. Expose Actual Budget over Tailscale HTTPS (persists across reboots):

   ```bash
   sudo tailscale serve --bg http://127.0.0.1:5006
   ```

   Access Actual at `https://apollo.<tailnet>.ts.net`. Rotate any service credentials after verifying the migration on `apollo`.

> **Future custom domains (`<service>.<host>.johnlin.ca` & `budget.johnlin.ca`):** `johnlin.ca` DNS is hosted on Cloudflare. To move off `ts.net` URLs and Pi-hole's self-signed/HTTP `:8080` UI without exposing either Pi publicly or compiling custom Go plugins:
> - Add wildcard `A` records in Cloudflare: `*.apollo.johnlin.ca` → `apollo`'s Tailscale IP, `*.atlas.johnlin.ca` → `atlas`'s Tailscale IP, and `budget.johnlin.ca` → `apollo`'s Tailscale IP.
> - Enable `security.acme` with `dnsProvider = "cloudflare"` (backed by cached `lego`, reading `CF_DNS_API_TOKEN` from a root-only `/var/lib/acme/cloudflare.env`) to issue per-host wildcard certs (`*.apollo.johnlin.ca` + `budget.johnlin.ca` on `apollo`; `*.atlas.johnlin.ca` on `atlas`, since a single `*.johnlin.ca` wildcard only covers one subdomain level).
> - Front local services (`127.0.0.1:8080` for `pihole.<host>.johnlin.ca`, `127.0.0.1:5006` for `budget.johnlin.ca`, etc.) with stock cached `services.caddy` on `:443` using `useACMEHost`, and remove `tailscale serve` on `:443` once Caddy takes over that port.

### Dual-site Tailscale DNS (`apollo` + `atlas`)

See [docs/tailscale-pihole-dns.md](../tailscale-pihole-dns.md) for the full Tailscale + Pi-hole DNS architecture, MagicDNS reverse-lookup setup (`revServers`), loop prevention (`--accept-dns=false`), and verification commands.

- Add both `apollo` and `atlas` Tailscale IPs under Tailscale Admin Console -> **DNS** -> **Global nameservers** (with **Override local DNS** enabled).
- Place `apollo` first when on the West Coast (San Jose) and reorder `atlas` first when on the East Coast (Toronto); the secondary host provides automatic failover.
- On `atlas`, approve the advertised **exit node** in the Tailscale Admin Console after first boot.

### Hermes Agent (`apollo` & `atlas`)

Both hosts ship `hermes-agent`, shared `~/.agents/{AGENTS.md,skills}`, and a lingering user service (`hermes-gateway.service`, gated on `~/.hermes/config.yaml` existing). No secrets live in git; run once per host after first boot:

1. Run the interactive setup wizard over SSH and configure OpenRouter (`OPENROUTER_API_KEY`), Discord bot token, and the Webapp/Mobile gateway (port `9120`):

   ```bash
   hermes setup
   ```

   Free built-in web search (DuckDuckGo/fetch) and OpenRouter `:online` models work without extra search API keys.

2. Start and verify the background gateway service:

   ```bash
   systemctl --user start hermes-gateway.service
   systemctl --user status hermes-gateway.service
   ```

3. Expose the Hermes mobile/webapp gateway over Tailscale HTTPS on port `9120` (avoids colliding with Actual Budget on `:443`; persists across reboots):

   ```bash
   sudo tailscale serve --bg --https=9120 http://127.0.0.1:9120
   ```

4. In the official Hermes iOS/Android app, choose **Connect to Self-Hosted** and point it at `https://<host>.<tailnet>.ts.net:9120`.

## Recovery and rollback

- **NixOS generation rollback:** if a future configuration breaks boot or services, roll back via `sudo nixos-rebuild switch --rollback`.
- **Full OS rollback:** power off the Pi, remove the NixOS SD card, and reinsert the untouched DietPi SD card.

## Adding a new Raspberry Pi host

1. Create `hosts/<name>/configuration.nix` and `hosts/<name>/home.nix` (importing `../../modules/home/profiles/personal/server.nix`).
2. Add `<name> = mkRpiNixosSystem { hostDir = "<name>"; hostname = "<name>"; username = "john"; };` under `nixosConfigurations` in `flake.nix`.
3. Add `<name>` to the `validate` matrix and `workflow_dispatch` host options in `.github/workflows/rpi.yml`, and to the host loop in `justfile`'s `rpi-check`.
4. Update `AGENTS.md` and `docs/runbooks/README.md`, then run `just check-all`.
