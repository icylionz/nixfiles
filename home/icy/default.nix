{
  config,
  pkgs,
  lib,
  inputs,
  ...
}: let
  # Keep the AppImage's bundled libraries out of the browser it launches.
  openpencilBrowserEnv = pkgs.writeText "openpencil-browser-env.bash" ''
    case "$0" in
      */xdg-open|xdg-open) unset LD_LIBRARY_PATH BASH_ENV ;;
    esac
  '';

  vaultConfig = "projects/knowledgebase/knowledge-base/.obsidian";
  obsidianStyle = config.programs.obsidian.defaultSettings;
  stylixSnippet = lib.findFirst (snippet: snippet.name == "Stylix Config") null obsidianStyle.cssSnippets;
  obsidianPlugin = id: repo: version: assets:
    pkgs.linkFarm "obsidian-${id}-${version}" (lib.mapAttrsToList (name: hash: {
      inherit name;
      path = pkgs.fetchurl {
        url = "https://github.com/${repo}/releases/download/${version}/${name}";
        inherit hash;
      };
    }) assets);
in {
  home.username = "icy";
  home.homeDirectory = "/home/icy";
  home.stateVersion = "25.05";

  programs.home-manager.enable = true;

  imports = [
    ./hyprland.nix
    ./waybar.nix
    ./dev.nix
    ./gaming.nix
    ./qbittorrent.nix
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

  # Override the profile's desktop entry in XDG_DATA_HOME for Rofi drun.
  xdg.dataFile."applications/openpencil.desktop".text = ''
    [Desktop Entry]
    Categories=Graphics;
    Comment=OpenPencil desktop app
    Exec=${pkgs.coreutils}/bin/env BASH_ENV=${openpencilBrowserEnv} openpencil %F
    StartupWMClass=OpenPencil
    Icon=OpenPencil
    Name=OpenPencil
    Terminal=false
    Type=Application
    MimeType=application/x-pencil-pen;application/x-sketch;application/x-figma;application/x-figjam;application/x-figma-slides;application/vnd.jgraph.mxfile;text/vnd.mermaid;x-scheme-handler/openpencil;
  '';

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
    obsidian
    xournalpp
    snapshot
    corefonts
    radeontop
    lm_sensors
    pkgs."stremio-linux-shell"
    inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.desktop
  ];

  # Use Stylix's native snippet without replacing the existing vault config.
  home.file."${vaultConfig}/snippets/${stylixSnippet.name}.css".text = stylixSnippet.text;
  home.file."${vaultConfig}/plugins/dataview" = {
    recursive = true;
    source = obsidianPlugin "dataview" "blacksmithgu/obsidian-dataview" "0.5.70" {
      "main.js" = "sha256:6bb1cf7010afad830e73575fca0e2bfbd3279c562e3d9d24f2d2f45161eb7d00";
      "manifest.json" = "sha256:9235db47112da81b85591c79ecb9ae2574e5e72207056e976472f90616286185";
      "styles.css" = "sha256:3306dd9032e00f989ba7233a37fd255bc4d3f4340cee661762e952f3f6aa1de9";
    };
  };
  home.file."${vaultConfig}/plugins/omnisearch" = {
    recursive = true;
    source = obsidianPlugin "omnisearch" "scambier/obsidian-omnisearch" "1.32.0" {
      "main.js" = "sha256:2734d64d4e483773f7921fd0710073519545f72c89f72caa9e96b3eaeb1e95ea";
      "manifest.json" = "sha256:0e48f87a7bce226c398782760f52c0b892aaa396cd5a762f48a200c7e779021f";
      "styles.css" = "sha256:c6a56b1a18ff867f12ebbb3a139060a249704281e1b449003ff487969621a2e6";
    };
  };
  home.activation.knowledgebaseObsidian = let
    merge = file: empty: jqOperation: value:
      lib.hm.generators.mkImpureConfigMerger {
        inherit pkgs empty jqOperation;
        format = "json";
        path = "${config.home.homeDirectory}/${vaultConfig}/${file}";
        staticSettings = (pkgs.formats.json {}).generate "obsidian-${file}" value;
      };
  in lib.hm.dag.entryAfter ["linkGeneration"] (
    (merge "appearance.json" "{}" ''
      ($dynamic * $static) | .enabledCssSnippets =
        ((($dynamic.enabledCssSnippets // []) + $static.enabledCssSnippets) | unique)
    '' (obsidianStyle.appearance // {
      theme = if config.stylix.polarity == "dark" then "obsidian" else "moonstone";
      enabledCssSnippets = [stylixSnippet.name];
    }))
    + (merge "community-plugins.json" "[]" ''($dynamic + $static) | unique'' ["dataview" "omnisearch"])
  );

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
