{ config, lib, ... }:
let
  forbiddenPackages = [
    "shpool"
    "gmailctl"
    "opencode"
    "opencode2"
    "pi"
    "pi-coding-agent"
    "antigravity"
    "antigravity-cli"
    "rclone"
    "tailscale"
    "mullvad"
    "mullvad-vpn"
    "zen"
    "zen-browser"
    "google-chrome"
    "localsend"
    "zed"
    "zed-editor"
  ];
  presentForbidden = builtins.filter (
    p: builtins.elem (lib.getName p) forbiddenPackages
  ) config.home.packages;
in
{
  imports = [
    # Neutral server profile (base + server + shpool config). Never import
    # profiles/personal/server.nix: shpool here belongs to IT.
    ../../modules/home/profiles/server.nix

    ../../modules/home/bash.nix
    ../../modules/home/herdr.nix
  ];

  assertions = [
    {
      assertion = !config.shpool.personal.enable;
      message = "nimbus must not enable shpool.personal.enable (shpool is IT-managed).";
    }
    {
      assertion = !config.dotfiles.nix.extraCaches.enable;
      message = "nimbus must keep dotfiles.nix.extraCaches.enable = false.";
    }
    {
      assertion = presentForbidden == [ ];
      message = "nimbus must not install personal/IT-managed packages: ${lib.concatStringsSep ", " (map lib.getName presentForbidden)}";
    }
  ];

  targets.genericLinux.enable = true;
  # Headless cloudtop: skip the non-NixOS GPU driver check/nag.
  targets.genericLinux.gpu.enable = false;

  # Work-managed nix-daemon, we are not in trusted-users.
  dotfiles.nix.extraCaches.enable = false;

  news.display = "silent";

  home.sessionPath = [
    "$HOME/.local/bin"
  ];

  programs.zsh.initContent = ''
    if [ -e /etc/bash_completion.d/hgd ]; then
      source /etc/bash_completion.d/hgd
    fi
    if [ -e /etc/bash_completion.d/jjd ]; then
      source /etc/bash_completion.d/jjd
    fi

    # Unalias jjd since ohmyzsh jj diff alias clashes against workspace function
    unalias jjd 2>/dev/null
  '';
}
