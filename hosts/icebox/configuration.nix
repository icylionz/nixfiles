{
  config,
  pkgs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # 6.18 has been flaky with DP-1 on this machine; use the stable 6.12 branch.
  boot.kernelPackages = pkgs.linuxPackages_6_12;

  # AMD GPU stability fixes
  boot.kernelParams = [
    "amdgpu.dc=1"
    "amdgpu.gpu_recovery=1"
  ];

  networking.hostName = "icebox";
  networking.networkmanager.enable = true;

  time.timeZone = "America/Barbados";

  nixpkgs.config.allowUnfree = true;
  nixpkgs.config.allowUnfreePredicate = pkg: true;
  nix.settings.experimental-features = ["nix-command" "flakes"];

  # X11 is still needed by GDM; Hyprland itself is Wayland.
  services.xserver.enable = true;
  services.xserver.videoDrivers = ["amdgpu"];
  services.displayManager.gdm.enable = true;

  # Extend Stylix's compiled shell theme only in the GDM greeter.
  systemd.user.services."org.gnome.Shell@gdm" = let
    inherit (config.lib.stylix) colors;
    theme = pkgs.runCommand "icebox-gdm-theme" {
      nativeBuildInputs = [pkgs.glib.dev pkgs.imagemagick];
    } ''
      mkdir -p "$out"
      magick ${config.stylix.image} -blur 0x5 -modulate 40,100,100 "$out/storm.jpg"
      for variant in light dark; do
        css="gnome-shell-$variant.css"
        gresource extract ${pkgs.gnome-shell}/share/gnome-shell/gnome-shell-theme.gresource \
          "/org/gnome/shell/theme/$css" > "$out/$css"
        cat >> "$out/$css" <<EOF
      #lockDialogGroup {
        background: #${colors.base00} url("file://$out/storm.jpg") center center no-repeat;
        background-size: cover;
      }
      .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item,
      .login-dialog .login-dialog-prompt-entry {
        font-family: "${config.stylix.fonts.monospace.name}";
        background-color: #${colors.base00};
        color: #${colors.base05};
        border-radius: 10px;
      }
      .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item:hover,
      .login-dialog-user-list-view .login-dialog-user-list .login-dialog-user-list-item:focus {
        background-color: #${colors.base01};
      }
      .login-dialog .login-dialog-prompt-entry:focus {
        box-shadow: inset 0 0 0 2px #${colors.base0D};
      }
      EOF
      done
    '';
  in {
    overrideStrategy = "asDropin";
    environment.G_RESOURCE_OVERLAYS = "/org/gnome/shell/theme=${theme}";
  };

  services.displayManager.defaultSession = "hyprland";
  services.gnome.gnome-keyring.enable = true;

  # Audio: PipeWire only.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;
    pulse.enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
  };

  hardware.graphics = {
    extraPackages = with pkgs; [
      rocmPackages.clr.icd
    ];
  };

  users.users.icy = {
    isNormalUser = true;
    description = "icy";
    extraGroups = ["networkmanager" "audio" "wheel" "video" "gamemode"];
    createHome = true;
    home = "/home/icy";
    shell = pkgs.bashInteractive;
  };

  # Prefer native Wayland for Electron apps; keep GPU workarounds app-specific.
  environment.sessionVariables = {
    ELECTRON_OZONE_PLATFORM_HINT = "wayland";
  };

  # Minimal system tools; all your desktop apps go via Home Manager.
  environment.systemPackages = with pkgs; [
    vim
    wget
    curl
    pciutils
    dig
  ];

  system.stateVersion = "25.05";
}
