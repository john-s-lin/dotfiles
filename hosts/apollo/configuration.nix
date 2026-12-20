# hosts/apollo/configuration.nix
# Shared Raspberry Pi base, Tailscale, and Cockpit come from modules/server/rpi.nix.
{ ... }:
{
  imports = [
    ../../modules/services/pihole.nix
  ];

  # Actual Budget (primary instance, hosted in San Jose).
  # Bound to localhost and exposed over Tailscale HTTPS via `tailscale serve`.
  # Keep the default dataDir (/var/lib/actual) stable after initial setup.
  users.users.actual = {
    isSystemUser = true;
    group = "actual";
    home = "/var/lib/actual";
  };
  users.groups.actual = { };

  services.actual = {
    enable = true;
    user = "actual";
    group = "actual";
    settings = {
      hostname = "127.0.0.1";
      port = 5006;
    };
  };
}
