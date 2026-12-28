{pkgs, ...}: {
  programs.steam = {
    enable = true;
    gamescopeSession.enable = true;
  };

  programs.gamemode.enable = true;

  # Stream this desktop to Moonlight clients (TV).
  services.sunshine.enable = true;
  # Without this, Sunshine probes the portal on every start and pops up the
  # screenshare picker.
  services.sunshine.settings.capture = "wlr";

  # LAN only. The web UI (47990) is left closed; use https://localhost:47990.
  networking.firewall.interfaces = let
    sunshinePorts = {
      allowedTCPPorts = [47984 47989 48010];
      allowedUDPPorts = [47998 47999 48000 48002 48010];
    };
  in {
    enp14s0 = sunshinePorts;
    wlp15s0 = sunshinePorts;
  };

  environment.systemPackages = with pkgs; [
    mangohud
    protonup-ng
    lutris
    wineWow64Packages.stable
    wine
    (wine.override {wineBuild = "wine64";})
    wine64
    wineWow64Packages.staging
    winetricks
    wineWow64Packages.waylandFull
  ];

  environment.sessionVariables.STEAM_EXTRA_COMPAT_TOOLS_PATHS = "$HOME/.steam/root/compatibilitytools.d";
}
