{
  config,
  pkgs,
  lib,
  ...
}: let
  # Hyprland 0.55+ deprecated the hyprlang (.conf) format in favour of Lua.
  # In the Home Manager lua schema each settings key becomes an `hl.<name>(...)`
  # call; binds are `hl.bind(keys, dispatcher, opts)` where the dispatcher is a
  # raw Lua expression injected via mkLuaInline.
  inline = lib.generators.mkLuaInline;
  mkBind = keys: dsp: {_args = [keys (inline dsp)];};
  mkBindOpts = keys: dsp: opts: {_args = [keys (inline dsp) opts];};

  # Seed for ~/.config/xpad/default-style ("key value" per line), themed via stylix.
  xpadDefaultStyle = pkgs.writeText "xpad-default-style" ''
    decorations 0
    width 300
    height 250
    confirm_destroy 1
    tray_enabled 1
    back #${config.lib.stylix.colors.base01}
    use_back 1
    text #${config.lib.stylix.colors.base05}
    use_text 1
    fontname ${config.stylix.fonts.sansSerif.name} 12
    toolbar 1
    auto_hide_toolbar 1
    scrollbar 1
    autostart_wait_systray 0
    autostart_new_pad 0
    autostart_display_pads 2
    hide_from_taskbar 1
  '';
in {
  stylix.targets.hyprlock.enable = false;
  stylix.targets.river.enable = false;

  # Terminal used by Hyprland binds.
  programs.kitty.enable = true;

  # Wayland desktop helpers & Hyprland ecosystem tools.
  home.packages = with pkgs; [
    rofi
    awww
    swaynotificationcenter
    grim
    slurp
    wl-clipboard
    swappy
    brightnessctl
    playerctl
    pavucontrol
    kdePackages.dolphin
    kdePackages.ark # Native Dolphin archive actions.
    (papirus-icon-theme.override {color = "brown";})
    blueman
    wdisplays
    networkmanagerapplet
    wlogout
    polkit_gnome
    xpad
  ];

  # Warm Dolphin's folder icons to match the existing dark Stylix Qt palette.
  xdg.configFile."kdeglobals".text = ''
    [Icons]
    Theme=Papirus-Dark
  '';

  xdg.configFile."rofi/config.rasi".text = ''
    configuration {
      show-icons: true;
      drun-display-format: "{name}";
      display-drun: "Apps";
      display-run: "Run";
    }
    @theme "icy"
  '';

  xdg.configFile."rofi/icy.rasi".text = with config.lib.stylix.colors; ''
    * {
      font: "${config.stylix.fonts.monospace.name} 11";
      background-color: transparent;
      text-color: #${base05};
      spacing: 0px;
    }
    window {
      width: 560px;
      background-color: #${base00};
      border: 2px;
      border-color: #${base0D};
      border-radius: 10px;
      padding: 10px;
    }
    mainbox {
      children: [ inputbar, message, listview ];
      spacing: 8px;
    }
    inputbar {
      children: [ prompt, entry ];
      padding: 10px 12px 16px;
      spacing: 16px;
      border: 0px 0px 1px;
      border-color: #${base01};
    }
    prompt { text-color: #${base04}; }
    entry {
      placeholder: "Search…";
      placeholder-color: #${base03};
    }
    listview {
      lines: 8;
      spacing: 2px;
      scrollbar: false;
    }
    element {
      padding: 9px 12px;
      spacing: 12px;
      border-radius: 6px;
    }
    element-icon { size: 22px; }
    element-text {
      vertical-align: 0.5;
      text-color: inherit;
      highlight: bold;
    }
    element selected {
      background-color: #${base0D};
      text-color: #${base00};
    }
  '';

  # xpad sticky notes. xpad rewrites ~/.config/xpad/default-style whenever its
  # preferences change, so seed it once instead of managing a read-only symlink.
  # Delete the file to re-apply these defaults on the next switch.
  home.activation.xpadDefaults = lib.hm.dag.entryAfter ["writeBoundary"] ''
    xpad_cfg="${config.xdg.configHome}/xpad/default-style"
    if [ ! -e "$xpad_cfg" ]; then
      run mkdir -p "$(dirname "$xpad_cfg")"
      run install -m 0644 ${xpadDefaultStyle} "$xpad_cfg"
    fi
  '';

  home.sessionVariables = {
    NIXOS_OZONE_WL = "1";
  };

  xdg.configFile."hypr/hyprland.lua".force = true;

  wayland.windowManager.hyprland = {
    enable = true;
    configType = "lua";
    # use system hyprland from NixOS module
    package = null;
    portalPackage = null;

    settings = {
      # Global config sections -> hl.config({ ... }).
      config = {
        general = {
          gaps_in = 5;
          gaps_out = 20;
          border_size = 2;
          "col.active_border" = "rgb(${config.lib.stylix.colors.base0D})";
          "col.inactive_border" = "rgb(${config.lib.stylix.colors.base03})";
          layout = "dwindle";
        };

        decoration = {
          rounding = 10;
          blur = {
            enabled = true;
            size = 6;
            passes = 2;
          };
        };

        animations.enabled = true;

        input = {
          kb_layout = "us";
          follow_mouse = 1;
          touchpad.natural_scroll = true;
        };

        cursor.no_hardware_cursors = true;
      };

      # Pin refresh rates: DP-1 at 144Hz, DP-2 at 60Hz.
      monitor = [
        {
          output = "DP-1";
          mode = "1920x1080@144";
          position = "0x0";
          scale = 1;
        }
        {
          output = "DP-2";
          mode = "1920x1080@60";
          position = "1920x0";
          scale = 1;
        }
        {
          output = "";
          mode = "preferred";
          position = "auto";
          scale = 1;
        }
      ];

      # Custom bezier curve + animations.
      curve._args = [
        "easeOutQuint"
        {
          type = "bezier";
          points = [[0.23 1] [0.32 1]];
        }
      ];

      animation = [
        {leaf = "windows"; enabled = true; speed = 7; bezier = "default";}
        {leaf = "windowsOut"; enabled = true; speed = 7; bezier = "default"; style = "popin 80%";}
        {leaf = "border"; enabled = true; speed = 10; bezier = "default";}
        {leaf = "fade"; enabled = true; speed = 7; bezier = "default";}
        {leaf = "workspaces"; enabled = true; speed = 6; bezier = "default";}
      ];

      # exec-once -> hl.on("hyprland.start", function() ... end).
      on._args = [
        "hyprland.start"
        (inline ''
          function()
            hl.exec_cmd("waybar")
            hl.exec_cmd("swaync")
            hl.exec_cmd("awww-daemon")
            hl.exec_cmd("${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1")
          end'')
      ];

      # Window rules.
      window_rule = [
        # Ignore client maximize requests (kitty opens maximized and covers other tiles).
        {match.class = ".*"; suppress_event = "maximize";}
        {match.title = "^(Picture-in-Picture)$"; float = true;}
        {match.title = "^(Picture-in-Picture)$"; pin = true;}
        {match.title = "^(Picture-in-Picture)$"; keep_aspect_ratio = true;}
        {match.title = "^(Picture-in-Picture)$"; border_size = 0;}
        # xpad notes should float instead of tiling.
        {match.class = "^(xpad)$"; float = true;}
        {
          match.class = "^(Xephyr)$";
          workspace = "6";
          fullscreen = true;
        }
      ];

      bind =
        [
          (mkBind "SUPER + Escape" ''hl.dsp.exec_cmd("wlogout")'')
          (mkBind "SUPER + Return" ''hl.dsp.exec_cmd("kitty")'')
          (mkBind "SUPER + ALT + w" ''hl.dsp.exec_cmd("$HOME/.local/bin/wallpaper-picker")'')
          (mkBind "SUPER + q" "hl.dsp.window.close()")
          (mkBind "SUPER + m" "hl.dsp.exit()")
          (mkBind "SUPER + e" ''hl.dsp.exec_cmd("dolphin")'')
          (mkBind "SUPER + v" ''hl.dsp.window.float({ action = "toggle" })'')
          (mkBind "SUPER + s" ''hl.dsp.layout("togglesplit")'')
          (mkBind "SUPER + Space" ''hl.dsp.exec_cmd("rofi -show drun")'')
          (mkBind "SUPER + p" ''hl.dsp.exec_cmd("rofi -show run")'')
          (mkBind "SUPER + f" ''hl.dsp.window.fullscreen({ action = "toggle" })'')
          (mkBind "SUPER + CTRL + l" ''hl.dsp.exec_cmd("hyprlock")'')
          (mkBind "SUPER + ALT + r" ''hl.dsp.exec_cmd("pkill waybar || true && waybar &")'')

          (mkBind "SUPER + CTRL + SHIFT + h" ''hl.dsp.workspace.move({ monitor = "l" })'')
          (mkBind "SUPER + CTRL + SHIFT + l" ''hl.dsp.workspace.move({ monitor = "r" })'')

          # xpad: new pad / toggle all pads.
          (mkBind "SUPER + n" ''hl.dsp.exec_cmd("xpad -n")'')
          (mkBind "SUPER + SHIFT + n" ''hl.dsp.exec_cmd("xpad -t")'')

          (mkBind "SUPER + SHIFT + s" ''hl.dsp.exec_cmd('grim -g "$(slurp)" - | wl-copy')'')
          (mkBind "SHIFT + Print" ''hl.dsp.exec_cmd('grim -g "$(slurp)" - | swappy -f -')'')

          (mkBind "SUPER + h" ''hl.dsp.focus({ direction = "l" })'')
          (mkBind "SUPER + j" ''hl.dsp.focus({ direction = "d" })'')
          (mkBind "SUPER + k" ''hl.dsp.focus({ direction = "u" })'')
          (mkBind "SUPER + l" ''hl.dsp.focus({ direction = "r" })'')

          # Mouse move/resize (bindm -> { mouse = true }).
          (mkBindOpts "SUPER + mouse:272" "hl.dsp.window.drag()" {mouse = true;})
          (mkBindOpts "SUPER + mouse:273" "hl.dsp.window.resize()" {mouse = true;})

          # Volume (bindel -> locked + repeating).
          (mkBindOpts "XF86AudioRaiseVolume" ''hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+")'' {locked = true; repeating = true;})
          (mkBindOpts "XF86AudioLowerVolume" ''hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-")'' {locked = true; repeating = true;})

          # Media keys (bindl -> locked).
          (mkBindOpts "XF86AudioMute" ''hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")'' {locked = true;})
          (mkBindOpts "XF86AudioPlay" ''hl.dsp.exec_cmd("playerctl play-pause")'' {locked = true;})
          (mkBindOpts "XF86AudioNext" ''hl.dsp.exec_cmd("playerctl next")'' {locked = true;})
          (mkBindOpts "XF86AudioPrev" ''hl.dsp.exec_cmd("playerctl previous")'' {locked = true;})
        ]
        # Workspace switch / move-to-workspace for 1..9.
        ++ map (n: mkBind "SUPER + ${toString n}" ''hl.dsp.focus({ workspace = "${toString n}" })'') (lib.range 1 9)
        ++ map (n: mkBind "SUPER + SHIFT + ${toString n}" ''hl.dsp.window.move({ workspace = "${toString n}" })'') (lib.range 1 9);
    };
  };

  # Idle + lock integration. The lock timeout is adjustable at runtime (waybar
  # custom/idle-lock), so hypridle reads a config rendered by idle-lock into
  # $XDG_STATE_HOME instead of a static Home Manager one.
  home.file.".local/bin/idle-lock" = {
    text = ''
      #!/usr/bin/env bash
      set -euo pipefail

      default_minutes=5
      min_minutes=1
      max_minutes=120
      state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/idle-lock"
      minutes_file="$state_dir/minutes"
      enabled_file="$state_dir/enabled"
      config_file="$state_dir/hypridle.conf"

      clamp_minutes() {
        local minutes="$1"

        if (( minutes < min_minutes )); then
          minutes=$min_minutes
        elif (( minutes > max_minutes )); then
          minutes=$max_minutes
        fi

        printf '%s\n' "$minutes"
      }

      load_minutes() {
        local minutes="$default_minutes"

        if [[ -f "$minutes_file" ]]; then
          read -r minutes < "$minutes_file"
        fi

        if [[ ! "$minutes" =~ ^[0-9]+$ ]]; then
          minutes=$default_minutes
        fi

        clamp_minutes "$minutes"
      }

      load_enabled() {
        local enabled=1

        if [[ -f "$enabled_file" ]]; then
          read -r enabled < "$enabled_file"
        fi

        if [[ "$enabled" == "0" ]]; then
          printf '0\n'
        else
          printf '1\n'
        fi
      }

      render() {
        mkdir -p "$state_dir"
        {
          printf 'general {\n'
          printf '  lock_cmd = pidof hyprlock || hyprlock\n'
          printf '  inhibit_sleep = 3\n'
          printf '  before_sleep_cmd = loginctl lock-session\n'
          printf '  after_sleep_cmd = hyprctl dispatch dpms on\n'
          printf '}\n'

          if [[ "$(load_enabled)" == "1" ]]; then
            printf '\nlistener {\n'
            printf '  timeout = %d\n' "$(( $(load_minutes) * 60 ))"
            printf '  on-timeout = loginctl lock-session\n'
            printf '}\n'
          fi
        } > "$config_file"
      }

      apply() {
        render
        if ! systemctl --user restart hypridle.service; then
          notify-send -u critical 'Idle lock failed' 'Check hypridle.service. Lock manually with Super+Ctrl+L.'
          return 1
        fi
        pkill -RTMIN+9 waybar >/dev/null 2>&1 || true
      }

      status() {
        local minutes
        minutes="$(load_minutes)"

        if ! systemctl --user is-active --quiet hypridle.service; then
          printf '{"text":"󰌿 error","class":"inactive","tooltip":"Idle lock service is not running"}\n'
        elif [[ "$(load_enabled)" == "1" ]]; then
          printf '{"text":"󰌾 %sm","class":"active","tooltip":"Screen locks after %s min idle\\nClick: disable · Scroll: ±1 min"}\n' "$minutes" "$minutes"
        else
          printf '{"text":"󰌿 off","class":"inactive","tooltip":"Idle lock disabled (%s min preset)\\nClick: enable · Scroll: ±1 min"}\n' "$minutes"
        fi
      }

      case "''${1:-status}" in
        status)
          status
          ;;
        render)
          render
          ;;
        toggle)
          mkdir -p "$state_dir"
          if [[ "$(load_enabled)" == "1" ]]; then
            printf '0\n' > "$enabled_file"
          else
            printf '1\n' > "$enabled_file"
          fi
          apply
          ;;
        adjust)
          mkdir -p "$state_dir"
          delta="''${2:-0}"
          clamp_minutes "$(( $(load_minutes) + delta ))" > "$minutes_file"
          apply
          ;;
        *)
          printf 'usage: %s [status|render|toggle|adjust DELTA]\n' "$0" >&2
          exit 1
          ;;
      esac
    '';
    executable = true;
  };

  services.hypridle.enable = true;

  systemd.user.services.hypridle.Service = {
    ExecStartPre = "${pkgs.bash}/bin/bash %h/.local/bin/idle-lock render";
    ExecStart = lib.mkForce "${lib.getExe pkgs.hypridle} -c %S/idle-lock/hypridle.conf";
  };

  programs.hyprlock = {
    enable = true;
    settings = let
      inherit (config.lib.stylix) colors;
      font = config.stylix.fonts.monospace.name;
    in {
      background = {
        path = "${config.stylix.image}";
        blur_passes = 2;
        blur_size = 3;
        brightness = 0.4;
      };

      label = [
        {
          text = "$TIME";
          font_family = "${font} Bold";
          font_size = 76;
          color = "rgb(${colors.base06})";
          position = "0, 90";
          halign = "center";
          valign = "center";
        }
        {
          text = ''cmd[update:60000] date +"%A, %d %B"'';
          font_family = font;
          font_size = 16;
          color = "rgb(${colors.base05})";
          position = "0, 12";
          halign = "center";
          valign = "center";
        }
      ];

      input-field = {
        size = "300, 48";
        position = "0, -74";
        rounding = 10;
        outline_thickness = 2;
        inner_color = "rgb(${colors.base00})";
        outer_color = "rgb(${colors.base0D})";
        check_color = "rgb(${colors.base05})";
        fail_color = "rgb(${colors.base08})";
        font_family = font;
        font_color = "rgb(${colors.base05})";
        dots_size = 0.22;
        dots_spacing = 0.35;
        fade_on_empty = false;
        placeholder_text = "  Password";
        check_text = "Checking…";
        fail_text = "$PAMFAIL$FPRINTFAIL";
        halign = "center";
        valign = "center";
      };
    };
  };
}
