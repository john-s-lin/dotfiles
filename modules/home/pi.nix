{
  inputs,
  pkgs,
  config,
  ...
}:
let
  mkPiLink =
    rel: config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.root}/modules/home/pi/${rel}";

  jsonFormat = pkgs.formats.json { };

  piSettings = {
    theme = "tokyo-passion";
    defaultProvider = "openrouter";
    defaultModel = "deepseek/deepseek-v4.1-flash-1214";
    packages = [
      "npm:pi-web-access"
      "npm:pi-subagents"
    ];
  };
in
{
  # Fallback coding agent. Auth via `/login openrouter` or OPENROUTER_API_KEY.
  # Skills & global instructions live in agents.nix.
  # Installing packages (`pi install npm:<pkg>`) requires node on PATH:
  #   nix shell nixpkgs#nodejs -c pi install npm:<package>
  # Then add the package to piSettings above so rebuilds keep it.
  home.packages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi ];

  home.file.".pi/agent/settings.json" = {
    source = jsonFormat.generate "pi-settings.json" piSettings;
    force = true;
  };

  # Out-of-store symlinks so manual edits take effect / hot-reload without a rebuild.
  home.file.".pi/agent/models.json".source = mkPiLink "models.json";
  home.file.".pi/agent/themes/tokyo-passion.json".source = mkPiLink "themes/tokyo-passion.json";
}
