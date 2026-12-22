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

  # Disable build-user reaping on this managed Mac: after each local build,
  # nix-daemon drops to a _nixbld* UID and calls kill(-1, SIGKILL), which emits
  # ES_EVENT_TYPE_AUTH_SIGNAL against protected security extensions on macOS.
  # Local builds run as root instead; nix-darwin still manages GC and Homebrew.
  nix.settings.build-users-group = lib.mkForce "";

  environment.shells = [ pkgs.zsh ];

  programs.bash.enable = false;
  programs.zsh.enable = false;

  users.users.${username} = {
    shell = pkgs.zsh;
    ignoreShellProgramCheck = true;
  };
}
