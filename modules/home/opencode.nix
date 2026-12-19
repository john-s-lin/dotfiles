{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
{
  programs.opencode = {
    enable = true;
    package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode2;
    settings = {
      # Workhorse: default coding model.
      model = "openrouter/deepseek/deepseek-v4.1-flash-1214";
      agents.title.model = "openrouter/thinkingmachines/inkling-2-mini:tee";
      permissions = [
        {
          action = "shell";
          resource = "sudo";
          effect = "deny";
        }
        {
          action = "shell";
          resource = "sudo *";
          effect = "deny";
        }
        {
          action = "shell";
          resource = "gmailctl apply";
          effect = "deny";
        }
        {
          action = "shell";
          resource = "gmailctl apply *";
          effect = "deny";
        }
      ];
    };
    agents = ./opencode/agents;
    context = ./agents/AGENTS.md;
  };

  # OpenCode 2 writes terminal state (theme overrides, panes, etc.) to cli.json.
  # Keep that file mutable in the dotfiles tree so app changes persist across hosts.
  xdg.configFile."opencode/cli.json".source =
    config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.root}/modules/home/opencode/cli.json";

  home.sessionVariables = {
    OPENCODE_ENABLE_EXA = 1;
  };

  home.shellAliases = {
    oc = "opencode2";
  };
}
