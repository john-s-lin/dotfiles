# Home Manager manages ~/.config/jj/config.toml as a read-only symlink.
# Keep per-machine identity ([user] name/email) and local overrides in
# ~/.config/jj/conf.d/local.toml — Jujutsu loads conf.d/*.toml after
# config.toml (mirroring ~/.gitconfig.local for Git) and rebuilds leave it alone.
# If conf.d/local.toml does not exist yet, activation seeds it from ~/.gitconfig.local.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  programs.jujutsu = {
    enable = true;
    settings = {
      fix.tools = {
        nixfmt = {
          command = [ "nixfmt" ];
          patterns = [ "glob:'**/*.nix'" ];
        };
        rustfmt = {
          command = [ "rustfmt" ];
          patterns = [ "glob:'**/*.rs'" ];
        };
        ruff = {
          command = [
            "ruff"
            "format"
            "-"
            "--stdin-filename=$path"
          ];
          patterns = [ "glob:'**/*.py'" ];
        };
        clang-format = {
          command = [
            "clang-format"
            "--assume-filename=$path"
          ];
          patterns = [
            "glob:'**/*.c'"
            "glob:'**/*.cc'"
            "glob:'**/*.cpp'"
            "glob:'**/*.h'"
            "glob:'**/*.hpp'"
          ];
        };
        taplo = {
          command = [
            "taplo"
            "fmt"
            "-"
          ];
          patterns = [ "glob:'**/*.toml'" ];
        };
        prettier = {
          command = [
            "prettier"
            "--stdin-filepath=$path"
          ];
          patterns = [
            "glob:'**/*.md'"
            "glob:'**/*.json'"
            "glob:'**/*.yaml'"
            "glob:'**/*.yml'"
          ];
        };
      };
    };
  };

  home.activation.jujutsuLocalIdentity = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    local_cfg="${config.xdg.configHome}/jj/conf.d/local.toml"
    git_local="${config.home.homeDirectory}/.gitconfig.local"

    if [ ! -e "$local_cfg" ] && [ -f "$git_local" ]; then
      jj_name="$(${pkgs.git}/bin/git config --file "$git_local" --get user.name || true)"
      jj_email="$(${pkgs.git}/bin/git config --file "$git_local" --get user.email || true)"

      if [ -n "$jj_name" ] || [ -n "$jj_email" ]; then
        if [ -n "''${DRY_RUN:-}" ]; then
          echo "Would seed $local_cfg from $git_local"
        else
          mkdir -p "$(dirname "$local_cfg")"
          {
            echo "# Seeded from ~/.gitconfig.local by Home Manager. Edit freely; rebuilds will not overwrite."
            echo "[user]"
            if [ -n "$jj_name" ]; then
              escaped_name="$(printf '%s' "$jj_name" | ${pkgs.gnused}/bin/sed 's/\\/\\\\/g; s/"/\\"/g')"
              printf 'name = "%s"\n' "$escaped_name"
            fi
            if [ -n "$jj_email" ]; then
              escaped_email="$(printf '%s' "$jj_email" | ${pkgs.gnused}/bin/sed 's/\\/\\\\/g; s/"/\\"/g')"
              printf 'email = "%s"\n' "$escaped_email"
            fi
          } > "$local_cfg"
        fi
      fi
    fi
  '';
}
