{
  config,
  lib,
  pkgs,
  username,
  ...
}:
{
  imports = [
    ../../modules/darwin/profiles/base.nix
  ];

  assertions = [
    {
      assertion =
        config.networking.hostName == null
        && config.networking.localHostName == null
        && config.networking.computerName == null;
      message = "gala must not set networking.{hostName,localHostName,computerName} (IT owns the hostname).";
    }
  ];

  # Disable nix-darwin's Nix management on this work-managed Mac so activation
  # does not run unconditional `dscl` writes against _nixbld* build users,
  # rewrite /etc/nix/nix.conf, or reload org.nixos.nix-daemon / org.nixos.nix-gc
  # LaunchDaemons—all of which trip endpoint security monitoring on rebuilds.
  nix.enable = false;
  nix.gc.automatic = lib.mkForce false;

  # When transitioning from nix.enable = true to false, nix-darwin deletes the
  # stale /etc/nix/nix.conf symlink without restoring the installer's backup.
  # Restore it automatically once; no-op on subsequent rebuilds.
  system.activationScripts.postActivation.text = ''
    if [ ! -e /etc/nix/nix.conf ] && [ -f /etc/nix/nix.conf.before-nix-darwin ]; then
      cp /etc/nix/nix.conf.before-nix-darwin /etc/nix/nix.conf
    fi
    if [ ! -e /etc/nix/nix.custom.conf ] && [ -f /etc/nix/nix.custom.conf.before-nix-darwin ]; then
      cp /etc/nix/nix.custom.conf.before-nix-darwin /etc/nix/nix.custom.conf
    fi
  '';

  environment.shells = [ pkgs.zsh ];

  programs.bash.enable = false;
  programs.zsh.enable = false;

  users.users.${username} = {
    shell = pkgs.zsh;
    ignoreShellProgramCheck = true;
  };
}
