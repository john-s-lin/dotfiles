{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.xdg)
    configHome
    dataHome
    cacheHome
    stateHome
    ;
in
{
  xdg.enable = true;

  # Redirect wget HSTS cache out of ~/.wget-hsts
  xdg.configFile."wget/wgetrc".text = ''
    hsts-file = ${cacheHome}/wget-hsts
  '';

  home.sessionVariables = {
    # Go
    GOPATH = "${dataHome}/go";
    GOMODCACHE = "${cacheHome}/go/mod";
    GOCACHE = "${cacheHome}/go-build";

    # Rust
    CARGO_HOME = "${dataHome}/cargo";
    RUSTUP_HOME = "${dataHome}/rustup";

    # Node / npm / Bun
    NPM_CONFIG_CACHE = "${cacheHome}/npm";
    NPM_CONFIG_USERCONFIG = "${configHome}/npm/npmrc";
    NODE_REPL_HISTORY = "${stateHome}/node_repl_history";
    BUN_INSTALL = "${dataHome}/bun";

    # Python
    PYTHON_HISTORY = "${stateHome}/python_history";

    # SQLite
    SQLITE_HISTORY = "${stateHome}/sqlite_history";

    # Less
    LESSHISTFILE = "${stateHome}/lesshst";

    # Docker
    DOCKER_CONFIG = "${configHome}/docker";

    # Wget
    WGETRC = "${configHome}/wget/wgetrc";

    # GNU Parallel
    PARALLEL_HOME = "${configHome}/parallel";
  }
  // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
    # Prevent macOS /etc/zshrc_Apple_Terminal from creating ~/.zsh_sessions
    SHELL_SESSIONS_DISABLE = 1;
  };
}
