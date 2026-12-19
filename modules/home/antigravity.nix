{ inputs, pkgs, ... }:
{
  home.packages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli ];

  home.file.".gemini/config/AGENTS.md".source = ./agents/AGENTS.md;
  home.file.".gemini/config/skills".source = ./agents/skills;
}
