{
  config,
  lib,
  ...
}:
let
  tailscale = lib.getExe config.services.tailscale.package;
in
{
  services.tailscale.enable = true;

  # nix-darwin's services.tailscale has no extraSetFlags option; enable
  # Tailscale SSH on activation once tailscaled is up and logged in.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    if ${tailscale} status --peers=false >/dev/null 2>&1; then
      ${tailscale} set --ssh
    fi
  '';
}
