{ pkgs, ... }:
{
  imports = [ ../../modules/home/profiles/personal/workstation.nix ];

  # Homebrew disabled the qbittorrent cask (Gatekeeper check); use nixpkgs.
  home.packages = [ pkgs.qbittorrent ];
}
