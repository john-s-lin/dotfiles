{
  inputs,
  lib,
  pkgs,
  ...
}:
let
  hermesPkg = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.hermes-agent;
in
{
  # Hermes Agent CLI + background gateway daemon.
  # No secrets in repo: configure host-locally with `hermes setup` / `hermes model`
  # (OpenRouter API key and Discord bot token live in ~/.hermes/.env).
  home.packages = [ hermesPkg ];

  # Persistent user service (stays up across disconnects when users.users.<name>.linger = true).
  # ConditionPathExists prevents crash-looping on fresh hosts before `hermes setup` is run.
  systemd.user.services.hermes-gateway = lib.mkIf pkgs.stdenv.isLinux {
    Unit = {
      Description = "Hermes Agent Gateway";
      After = [ "network-online.target" ];
      Wants = [ "network-online.target" ];
      ConditionPathExists = "%h/.hermes/config.yaml";
    };
    Service = {
      Type = "simple";
      WorkingDirectory = "%h";
      ExecStart = "${lib.getExe hermesPkg} gateway run";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install = {
      WantedBy = [ "default.target" ];
    };
  };
}
