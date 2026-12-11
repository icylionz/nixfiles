{
  config,
  pkgs,
  inputs,
  ...
}: {
  home.username = "icy";
  home.homeDirectory = "/home/icy";
  home.stateVersion = "25.05";

  programs.home-manager.enable = true;

  imports = [
    ./hyprland.nix
    ./waybar.nix
    ./dev.nix
    ./gaming.nix
    ./spicetify.nix
    ./wallpaper.nix
    ./flatpak.nix
    ./browser.nix
  ];
  xdg.desktopEntries.citrix-xephyr = {
    name = "Citrix Workspace (Xephyr)";
    comment = "Open Citrix ICA sessions inside nested X11";
    exec = "citrix-ica %f";
    terminal = false;
    type = "Application";
    mimeType = ["application/x-ica"];
    categories = ["Network" "RemoteAccess"];
  };

  xdg.configFile."mimeapps.list".force = true;
  xdg.dataFile."applications/mimeapps.list".force = true;
  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "inode/directory" = "org.kde.dolphin.desktop";
      "application/x-directory" = "org.kde.dolphin.desktop";
      "application/x-ica" = "citrix-xephyr.desktop";
    };
  };

  xdg.dataFile."dolphin/view_properties/global/.directory".text = ''
    [Dolphin]
    SortOrder=1
    SortRole=modificationtime
    Version=4
    ViewMode=1
  '';

  programs.bash = {
    enable = true;
    enableCompletion = true;
    shellAliases = {
      vim = "nvim";
      vi = "nvim";
    };
    initExtra = ''
      PS1="\u@\h:\w\$ "

      export PATH="$HOME/.local/bin:$PATH"
      export EDITOR=nvim
    '';
  };

  home.sessionVariables = {
    XDG_DATA_DIRS = "$HOME/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:$XDG_DATA_DIRS";
  };

  # Common CLI utilities.
  home.packages = with pkgs; [
    ripgrep
    fd
    htop
    (btop.override {rocmSupport = true;})
    jq
    openssl
    zip
    unzip
    proton-vpn
    qalculate-gtk
    xournalpp
    snapshot
    corefonts
    radeontop
    lm_sensors
    pkgs."stremio-linux-shell"
    inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.desktop
  ];

  # Discord screen share on Wayland needs PipeWire capture and working compositing.
  home.file.".config/discord/flags.conf".text = ''
    --enable-features=WebRTCPipeWireCapturer
  '';

  # Keep AMD/Electron GPU workaround scoped to apps that still need it.
  home.file.".config/heroic/flags.conf".text = ''
    --disable-gpu
    --disable-software-rasterizer
    --disable-gpu-compositing
  '';
}
