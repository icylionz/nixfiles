{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    git
    glab
    gcc
    gnumake
    pkg-config
  ];
}

