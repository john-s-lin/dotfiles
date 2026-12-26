{
  inputs,
  lib,
  pkgs,
  config,
  ...
}:
{
  # Fallback coding agent. No secrets in repo: auth with `/login openrouter`
  # (OAuth) or OPENROUTER_API_KEY. Skills come from ~/.agents/skills (agents.nix);
  # global instructions from ~/.pi/agent/AGENTS.md (agents.nix).
  # Local models (Ollama/LM Studio/vLLM): see pi/models.json in pi docs.
  home.packages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi ];

  # NOTE: adding a package with `pi install ...` (e.g. npm:pi-subagents)
  # requires a node/npm on PATH at install time. The bundled pi runtime is
  # enough to *run* packages, but `pi install` shells out to node. Run it
  # transiently without persisting a dependency:
  #   nix shell nixpkgs#nodejs -c pi install npm:<package>
  # Then add the package to modules/home/pi/settings.json so rebuilds keep it.
  #
  # pi writes volatile state (lastChangelogVersion, extensionChangelogVersions)
  # back into ~/.pi/agent/settings.json on every pi or extension update, and has
  # no setting to disable that. Keep ~/.pi/agent/settings.json as a regular
  # writable file and overlay the declarative keys from ./pi/settings.json on
  # activation so pi's runtime state stays local and never dirties the repo.
  home.activation.piSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    target="${config.home.homeDirectory}/.pi/agent/settings.json"
    managed="${./pi/settings.json}"

    if [ -n "''${DRY_RUN:-}" ]; then
      echo "Would merge $managed into $target"
    else
      mkdir -p "$(dirname "$target")"
      tmp="$(mktemp "$target.tmp.XXXXXX")"
      if [ -f "$target" ] && [ ! -L "$target" ] && ${pkgs.jq}/bin/jq -e 'type == "object"' "$target" >/dev/null 2>&1; then
        ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$target" "$managed" > "$tmp"
      else
        rm -f "$target"
        cp "$managed" "$tmp"
      fi
      chmod 644 "$tmp"
      mv "$tmp" "$target"
    fi
  '';

  # Out-of-store symlink so manual edits (custom headers, provider overrides)
  # take effect without a rebuild.
  home.file.".pi/agent/models.json".source =
    config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.root}/modules/home/pi/models.json";

  # Custom theme matching the terminal palette (tokyo-passion in ghostty.nix /
  # alacritty.nix). Out-of-store symlink so editing the repo file hot-reloads
  # in a running pi.
  home.file.".pi/agent/themes/tokyo-passion.json".source =
    config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.root}/modules/home/pi/themes/tokyo-passion.json";

  # Not managed (pi-owned cache/state): models-store.json, sessions/, auth.json
}
