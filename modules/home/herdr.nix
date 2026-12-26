{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  options.herdr.tui.enable = lib.mkEnableOption "the legacy herdr TUI and config";

  config = lib.mkMerge [
    {
      home.packages = [ llmAgents.herdr-core ];
    }
    (lib.mkIf config.herdr.tui.enable {
      home.packages = [ llmAgents.herdr ];
      xdg.configFile."herdr/config.toml".source = ./herdr/config.toml;
    })
  ];
}
