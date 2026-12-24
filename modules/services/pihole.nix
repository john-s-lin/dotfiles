# Shared Tailscale-only Pi-hole v6 module for Raspberry Pi hosts (apollo, atlas).
# Core pihole.toml settings stay declarative in Nix; adlists, allow/deny rules,
# client groups, and temporary pauses remain editable in the Pi-hole web UI
# (stored in /var/lib/pihole/gravity.db).
{ ... }:
{
  services.pihole-ftl = {
    enable = true;
    # Keep DNS and web UI restricted to Tailscale (tailscale0 is trusted in
    # modules/services/tailscale.nix); do not expose port 53/8080 on LAN.
    openFirewallDNS = false;
    openFirewallWebserver = false;

    # Bound SQLite query history for microSD card longevity.
    queryLogDeleter = {
      enable = true;
      age = 30;
    };

    # Baseline blocklist seeded on startup; additional lists can be managed in UI.
    lists = [
      {
        url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
        description = "Steven Black's unified adlist";
      }
    ];

    settings = {
      dns = {
        # Required for queries arriving from Tailscale's 100.64.0.0/10 subnet
        # ("LOCAL" drops non-LAN peers). Firewall still blocks non-tailscale0.
        listeningMode = "ALL";
        # Cloudflare for Families (malware + adult content filtering).
        upstreams = [
          "1.1.1.3"
          "1.0.0.3"
        ];
        # Resolve Tailscale client IPs to MagicDNS hostnames in Pi-hole logs.
        revServers = [
          "true,100.64.0.0/10,100.100.100.100"
        ];
      };
    };
  };

  # Prevent DNS loops when this host is a Tailscale Global Nameserver with
  # "Override DNS servers" enabled; tailscaled still serves MagicDNS locally
  # on 100.100.100.100 for revServers PTR lookups.
  services.tailscale.extraSetFlags = [ "--accept-dns=false" ];

  services.pihole-web = {
    enable = true;
    # Port 8080 avoids colliding with Tailscale Serve / reverse proxies on 80/443
    # and Cockpit on 9090. Reachable over Tailscale at http://<host>:8080/admin.
    ports = [ 8080 ];
  };
}
