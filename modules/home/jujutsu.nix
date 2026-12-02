# Home Manager manages ~/.config/jj/config.toml as a read-only symlink.
# Keep per-machine identity ([user] name/email) and local overrides in
# ~/.config/jj/conf.d/local.toml — Jujutsu loads conf.d/*.toml after
# config.toml (mirroring ~/.gitconfig.local for Git) and rebuilds leave it alone.
{ ... }:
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
}
