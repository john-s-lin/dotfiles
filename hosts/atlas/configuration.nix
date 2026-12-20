# hosts/atlas/configuration.nix
# Target NixOS configuration for atlas, validated in CI ahead of the planned
# on-site SD card swap. Do not deploy remotely to DietPi atlas.
# Shared Raspberry Pi base, Tailscale, and Cockpit come from modules/server/rpi.nix.
{ ... }:
{
  imports = [
    ../../modules/services/pihole.nix
  ];

  time.timeZone = "America/Toronto";

  services.tailscale = {
    useRoutingFeatures = "server";
    extraSetFlags = [ "--advertise-exit-node" ];
  };
}
