# Tailscale-Wide Ad & Tracker Blocking with Pi-hole

All tailnet devices route DNS through Pi-hole on `atlas` via Tailscale's Global Nameservers, with per-device hostname attribution via Tailscale MagicDNS reverse lookups.

This document captures the current DietPi + Docker setup on `atlas` and the exact NixOS configuration required to recreate it durably when migrating `atlas` (and `apollo`) to NixOS.

## How it works

1. **Client queries**: Tailscale clients send DNS queries to Tailscale's local forwarder (`100.100.100.100`), which forwards them to `atlas`'s Tailscale IP because **Override DNS servers** is enabled in the Tailscale Admin Console.
2. **Loop prevention**: `atlas` runs with `tailscale set --accept-dns=false` (`CorpDNS: false`), so `atlas` itself never routes general upstream lookups back through Tailscale Global Nameservers.
3. **Per-device hostnames**: Pi-hole receives each client's real `100.x.y.z` Tailscale IP and forwards reverse lookups for `100.64.0.0/10` to `100.100.100.100` via `dns.revServers`. Even with `--accept-dns=false`, `tailscaled` still serves local MagicDNS PTR/A records on `100.100.100.100`, so queries do not loop.

## Tailscale Admin Console (control plane)

These settings live in the Tailscale Admin Console and persist independently of the host OS:

- **DNS → Nameservers → Global nameservers**: add `atlas`'s Tailscale IP (`tailscale ip -4`). Once `apollo` is also running Pi-hole, add both IPs for automatic failover (see [rpi-nixos-fresh-install.md](./runbooks/rpi-nixos-fresh-install.md#dual-site-tailscale-dns-apollo--atlas)).
- **Override DNS servers**: **ON** (forces clients to use Pi-hole instead of local DHCP/ISP DNS).
- **ACLs**: if restricting tailnet traffic, allow clients to reach `tcp:53` and `udp:53` on the Pi-hole host(s).

> If `atlas` receives a new Tailscale IP during the NixOS SD card swap, update the Global Nameservers entry in the Tailscale Admin Console.

## Current setup on DietPi `atlas` (pre-NixOS baseline)

`atlas` currently runs DietPi with standalone Home Manager and Pi-hole v6 (`pihole/pihole:latest`) in Docker via `/home/dietpi/docker_apps/pihole/compose.yaml`.

Key settings on `atlas`:

- **Tailscale**: `tailscale set --accept-dns=false` (`CorpDNS: false`), advertising exit node.
- **Docker networking**: default bridge network (`pihole_default`) with ports `53/tcp`, `53/udp`, `80/tcp`, `443/tcp` published. `network_mode: host` is **not** required here — Docker's iptables DNAT preserves the real `100.x.y.z` client source IPs, and the container can reach `100.100.100.100` directly.
- **Pi-hole environment variables** in `/home/dietpi/docker_apps/pihole/compose.yaml`:

  ```yaml
  environment:
    TZ: 'America/Toronto'
    FTLCONF_dns_listeningMode: 'all'
    FTLCONF_dns_upstreams: '1.1.1.3;1.0.0.3'
    # Reverse DNS for Tailscale MagicDNS
    FTLCONF_dns_revServers: 'true,100.64.0.0/10,100.100.100.100'
  ```

## Recreating durably on NixOS (`atlas` & `apollo`)

The repository already defines native Pi-hole v6 in `modules/services/pihole.nix` and Tailscale in `modules/services/tailscale.nix` (imported by `hosts/atlas/configuration.nix` and `hosts/apollo/configuration.nix`).

`modules/services/pihole.nix` already bakes in the settings needed to match the DietPi baseline:

- `services.pihole-ftl.settings.dns.listeningMode = "ALL"`
- `services.pihole-ftl.settings.dns.upstreams = [ "1.1.1.3" "1.0.0.3" ]`
- `services.pihole-ftl.settings.dns.revServers = [ "true,100.64.0.0/10,100.100.100.100" ]`
- `services.tailscale.extraSetFlags = [ "--accept-dns=false" ]` (merged with `--ssh` from `modules/services/tailscale.nix` and `--advertise-exit-node` on `atlas`)

When cutting `atlas` over to NixOS via [docs/runbooks/rpi-nixos-fresh-install.md](./runbooks/rpi-nixos-fresh-install.md):

1. **Migrate UI-managed Pi-hole state (optional)**: `modules/services/pihole.nix` keeps core `pihole.toml` settings declarative while leaving adlists, allow/deny rules, and client groups editable in `/var/lib/pihole/gravity.db`. Before swapping SD cards, export a Teleporter backup from the DietPi Pi-hole web UI (**Settings → Teleporter**) and import it on NixOS (`http://atlas:8080/admin`).
2. **Update Tailscale Global Nameservers if IP changes**: if `atlas` receives a new Tailscale IP on first boot, update it in Tailscale Admin Console → **DNS** → **Global nameservers**.

## Verification

Run these checks after any Pi-hole or Tailscale DNS change:

1. **From any Tailscale client** (e.g. `orion`):

   ```bash
   nslookup doubleclick.net
   ```

   Expected: `Server: 100.100.100.100`, `Address: 0.0.0.0`.

2. **On the Pi-hole host** (loop protection):

   ```bash
   tailscale debug prefs | grep CorpDNS
   ```

   Expected: `"CorpDNS": false`.

3. **Reverse DNS through MagicDNS and Pi-hole**:

   ```bash
   # Against MagicDNS directly:
   dig -x <client-tailscale-ip> @100.100.100.100 +short

   # Against Pi-hole itself (replace with `docker exec pihole ...` on DietPi):
   dig -x <client-tailscale-ip> @127.0.0.1 +short
   ```

   Expected: `<device>.<tailnet>.ts.net.` for both.

4. **Pi-hole client hostname table**:

   ```bash
   # On DietPi (Docker):
   docker exec pihole pihole-FTL sqlite3 /etc/pihole/pihole-FTL.db \
     "SELECT ip, name FROM network_addresses WHERE ip LIKE '100.%' ORDER BY lastSeen DESC;"

   # On NixOS:
   pihole-FTL sqlite3 /var/lib/pihole/pihole-FTL.db \
     "SELECT ip, name FROM network_addresses WHERE ip LIKE '100.%' ORDER BY lastSeen DESC;"
   ```

   Expected: active tailnet IPs show `<device>.<tailnet>.ts.net` instead of blank names.

## Common gotchas

- **Ads still appear in browsers**: Chrome, Firefox, and Safari (iCloud Private Relay) may use DNS-over-HTTPS (DoH), bypassing system/Tailscale DNS. Disable Secure DNS / Private Relay if blocking is bypassed.
- **All clients show up as a single IP**: occurs if Tailscale DNS points to Pi-hole's LAN IP through a subnet router with SNAT enabled (`--snat-subnet-routes=true`), or if a container proxy NATs traffic. Always point Tailscale Global Nameservers directly at Pi-hole's `100.x.y.z` Tailscale IP.
- **Single point of failure**: while only `atlas` is listed in Global Nameservers with **Override DNS servers** enabled, taking `atlas` offline breaks DNS across the tailnet. Adding `apollo` as a second Pi-hole resolves this.
- **Bare MagicDNS hostnames fail on macOS (`nix-darwin` `tailscaled`)**: open-source `tailscaled` registers a Supplemental DNS resolver whose `SearchDomains` is dropped in favor of Wi-Fi's DHCP search domain (e.g., `home`), so `atlas` fails to resolve while `atlas.<tailnet>.ts.net` works. Set the MagicDNS suffix locally on Wi-Fi without checking it into git:

  ```bash
  networksetup -setsearchdomains Wi-Fi "$(tailscale status --json | jq -r .MagicDNSSuffix)"
  ```
