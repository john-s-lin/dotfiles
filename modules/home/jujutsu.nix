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
