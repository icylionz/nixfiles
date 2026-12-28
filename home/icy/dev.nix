{
  config,
  pkgs,
  inputs,
  ...
}: let
  citrixIca = pkgs.writeShellApplication {
    name = "citrix-ica";
    bashOptions = [];
    runtimeInputs = with pkgs; [
      citrix-workspace
      coreutils
      hyprland
      libnotify
      util-linux
      xauth
      xdpyinfo
      xorg-server
    ];
    text = ''
      set -u

      ICA="''${1:-}"

      if [[ -z "$ICA" || ! -f "$ICA" ]]; then
          notify-send "Citrix" "Invalid or missing ICA file"
          exit 1
      fi

      ICA="$(realpath "$ICA")"

      hyprctl dispatch workspace 6

      # Keep the parent display's credentials for Xephyr itself.
      auth=$(mktemp) || exit 1
      XEPHYR_PID=
      cleanup() {
          if [[ -n "$XEPHYR_PID" ]]; then
              kill "$XEPHYR_PID" 2>/dev/null || true
          fi
          rm -f "$auth"
      }
      trap cleanup EXIT
      cookie=$(mcookie) || exit 1
      printf 'add :9 . %s\n' "$cookie" | xauth -q -f "$auth" source - || exit 1

      Xephyr :9 \
          -screen 1920x1080 \
          -resizeable \
          -nolisten tcp \
          -auth "$auth" &

      XEPHYR_PID=$!

      export XAUTHORITY="$auth"
      for ((i = 0; i < 50; i++)); do
          if ! kill -0 "$XEPHYR_PID" 2>/dev/null; then
              notify-send "Citrix" "Xephyr failed to start. Check whether display :9 is already in use."
              exit 1
          fi
          if xdpyinfo -display :9 >/dev/null 2>&1; then
              break
          fi
          sleep 0.1
      done
      if (( i == 50 )); then
          notify-send "Citrix" "Could not start the nested X display"
          exit 1
      fi

      env \
          -u WAYLAND_DISPLAY \
          DISPLAY=:9 \
          XDG_SESSION_TYPE=x11 \
          GDK_BACKEND=x11 \
          wfica -span oa "$ICA"
    '';
  };

  penpotVersion = "2.20.0";
  penpotUrl = "http://localhost:9001";
  penpotEnvironment = {
    PENPOT_PUBLIC_URI = penpotUrl;
    # This instance only listens on loopback; no HTTPS or mail server.
    PENPOT_FLAGS = "enable-mcp enable-registration enable-login-with-password disable-email-verification disable-secure-session-cookies disable-admin-console";
  };
  penpotSecret = {PENPOT_SECRET_KEY = "\${PENPOT_SECRET_KEY}";};
  penpotRedis = {PENPOT_REDIS_URI = "redis://penpot-valkey/0";};
  penpotCompose = pkgs.writeText "penpot-compose.json" (builtins.toJSON {
    volumes = {
      postgres = {};
      assets = {};
    };
    services = {
      penpot-frontend = {
        image = "docker.io/penpotapp/frontend:${penpotVersion}";
        restart = "on-failure";
        ports = ["127.0.0.1:9001:8080"];
        volumes = ["assets:/opt/data/assets"];
        depends_on = ["penpot-backend" "penpot-exporter" "penpot-mcp"];
        environment = penpotEnvironment;
      };
      penpot-backend = {
        image = "docker.io/penpotapp/backend:${penpotVersion}";
        restart = "on-failure";
        volumes = ["assets:/opt/data/assets"];
        depends_on = {
          penpot-postgres.condition = "service_healthy";
          penpot-valkey.condition = "service_healthy";
        };
        environment = penpotEnvironment // penpotSecret // penpotRedis // {
          PENPOT_DATABASE_URI = "postgresql://penpot-postgres/penpot";
          PENPOT_DATABASE_USERNAME = "penpot";
          PENPOT_DATABASE_PASSWORD = "\${PENPOT_DATABASE_PASSWORD}";
          PENPOT_OBJECTS_STORAGE_BACKEND = "fs";
          PENPOT_OBJECTS_STORAGE_FS_DIRECTORY = "/opt/data/assets";
          PENPOT_TELEMETRY_ENABLED = "false";
        };
      };
      penpot-exporter = {
        image = "docker.io/penpotapp/exporter:${penpotVersion}";
        restart = "on-failure";
        depends_on.penpot-valkey.condition = "service_healthy";
        environment = penpotEnvironment // penpotSecret // penpotRedis // {
          PENPOT_INTERNAL_URI = "http://penpot-frontend:8080";
        };
      };
      penpot-mcp = {
        image = "docker.io/penpotapp/mcp:${penpotVersion}";
        restart = "on-failure";
      };
      penpot-postgres = {
        image = "docker.io/library/postgres:15";
        restart = "on-failure";
        stop_signal = "SIGINT";
        volumes = ["postgres:/var/lib/postgresql/data"];
        environment = {
          POSTGRES_DB = "penpot";
          POSTGRES_USER = "penpot";
          POSTGRES_PASSWORD = "\${PENPOT_DATABASE_PASSWORD}";
          POSTGRES_INITDB_ARGS = "--data-checksums";
        };
        healthcheck = {
          test = ["CMD" "pg_isready" "-h" "127.0.0.1" "-U" "penpot"];
          interval = "2s";
          timeout = "3s";
          retries = 15;
        };
      };
      penpot-valkey = {
        image = "docker.io/valkey/valkey:8.1";
        restart = "on-failure";
        environment.VALKEY_EXTRA_FLAGS = "--maxmemory 128mb --maxmemory-policy volatile-lfu";
        healthcheck = {
          test = ["CMD-SHELL" "valkey-cli ping | grep -q PONG"];
          interval = "2s";
          timeout = "3s";
          retries = 15;
        };
      };
    };
  });
  penpot = pkgs.writeShellApplication {
    name = "penpot-compose";
    runtimeInputs = [pkgs.coreutils pkgs.openssl pkgs.podman pkgs.podman-compose];
    text = ''
      umask 077
      env_file="$STATE_DIRECTORY/compose.env"
      if [[ ! -e "$env_file" ]]; then
        secret=$(openssl rand -hex 64)
        password=$(openssl rand -hex 32)
        printf 'PENPOT_SECRET_KEY=%s\nPENPOT_DATABASE_PASSWORD=%s\n' "$secret" "$password" > "$env_file.tmp"
        mv "$env_file.tmp" "$env_file"
      fi
      exec podman-compose --env-file "$env_file" -p penpot -f ${penpotCompose} "$@"
    '';
  };
in {
  imports = [
    inputs.nixvim.homeModules.nixvim
  ];

  # Coding / dev tools.
  home.packages = with pkgs; [
    go
    jdk21
    maven
    gradle
    nodejs_latest
    pnpm
    python3
    podman
    podman-compose
    podman-desktop
    podman-tui
    terraform
    sqlc
    templ
    codex
    pi-coding-agent
    uv
    claude-code
    t3code
    citrixIca
    citrix-workspace
    xorg-server
    openbox
  ];

  systemd.user.services.penpot = {
    Unit.Description = "Penpot and its MCP server (rootless Podman)";
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "penpot";
      StateDirectoryMode = "0700";
      TimeoutStartSec = "15min";
      ExecStart = "${penpot}/bin/penpot-compose up -d";
      ExecStop = "${penpot}/bin/penpot-compose down";
    };
  };

  xdg.desktopEntries.penpot = {
    name = "Penpot";
    comment = "Start local Penpot and open it in your browser";
    icon = "applications-graphics";
    categories = ["Graphics"];
    exec = pkgs.lib.getExe (pkgs.writeShellApplication {
      name = "open-penpot";
      runtimeInputs = [pkgs.systemd pkgs.libnotify pkgs.curl pkgs.coreutils pkgs.xdg-utils];
      text = ''
        if ! systemctl --user start penpot.service; then
          notify-send -u critical Penpot "Startup failed. See journalctl --user -u penpot"
          exit 1
        fi
        for _ in {1..90}; do
          if curl --noproxy '*' -fs --max-time 2 -o /dev/null ${penpotUrl}/api/rpc/command/get-profile; then
            exec xdg-open ${penpotUrl}
          fi
          sleep 1
        done
        notify-send -u critical Penpot "Server did not become ready at ${penpotUrl}"
        exit 1
      '';
    });
  };

  xdg.desktopEntries.penpot-stop = {
    name = "Stop Penpot";
    comment = "Stop the local Penpot containers and free memory";
    icon = "media-playback-stop";
    categories = ["Graphics"];
    exec = "${pkgs.systemd}/bin/systemctl --user stop penpot.service";
  };

  home.file.".pi/agent/mcp.json".text = builtins.toJSON {
    mcpServers.blender = {
      command = "${pkgs.uv}/bin/uvx";
      args = ["mcp-for-blender==2.6.7"];
      description = "Inspect and edit scenes in the local Blender instance.";
    };
    mcpServers.penpot = {
      url = "${penpotUrl}/mcp/stream";
      # Store only the key (not the server URL) in this private file.
      headers.Authorization = "!key=$(${pkgs.coreutils}/bin/cat '${config.xdg.configHome}/penpot/mcp-token') && test -n \"$key\" && printf 'Bearer %s' \"$key\"";
      description = "Inspect and edit designs in the local Penpot instance.";
    };
  };

  programs.git = {
    enable = true;
    settings = {
      user = {
        name = "icy";
        email = "kinglioniod@gmail.com";
      };

      init.defaultBranch = "main";
      pull.rebase = "false";
      push.autoSetupRemote = "true";
      core.editor = "nvim";
      diff.colorMoved = "default";
      core.autocrlf = "input";
      status.submoduleSummary = "true";
      credential.helper = "cache --timeout=7200";
    };
  };

  programs.nixvim = {
    enable = true;
    nixpkgs.source = inputs.nixpkgs;

    globals.mapleader = " ";
    globals.maplocalleader = " ";

    opts = {
      number = true;
      relativenumber = true;
      clipboard = "unnamedplus";
      shiftwidth = 2;
      tabstop = 2;
      expandtab = true;
      smartindent = true;
      wrap = false;
      swapfile = false;
      backup = false;
      undofile = true;
      hlsearch = false;
      incsearch = true;
      termguicolors = true;
      scrolloff = 8;
      updatetime = 50;
      signcolumn = "yes";
      colorcolumn = "80";
    };

    keymaps = [
      # Basic
      {
        mode = "n";
        key = "<leader>ss";
        action = "<cmd>w<CR>";
        options.desc = "Save file";
      }
      {
        mode = "i";
        key = "jj";
        action = "<Esc>";
        options.desc = "Exit insert mode";
      }

      # Jump history (also available with the built-in Ctrl-o / Ctrl-i).
      {
        mode = "n";
        key = "<leader>jb";
        action = "<C-o>";
        options.desc = "Jump back";
      }
      {
        mode = "n";
        key = "<leader>jf";
        action = "<C-i>";
        options.desc = "Jump forward";
      }
      {
        mode = "n";
        key = "<leader>jj";
        action = "<cmd>Telescope jumplist<CR>";
        options.desc = "Find jump history";
      }

      # Marks: ma sets mark a; 'a jumps to its line; `a to its exact position.
      # Lowercase marks are file-local; uppercase marks work across files.
      {
        mode = "n";
        key = "<leader>fm";
        action = "<cmd>Telescope marks<CR>";
        options.desc = "Find marks";
      }

      # Buffer navigation
      {
        mode = "n";
        key = "<leader>bn";
        action = "<cmd>bnext<CR>";
        options.desc = "Next buffer";
      }
      {
        mode = "n";
        key = "<leader>bp";
        action = "<cmd>bprevious<CR>";
        options.desc = "Previous buffer";
      }
      {
        mode = "n";
        key = "<leader>xb";
        action = "<cmd>bd<CR>";
        options.desc = "Close buffer";
      }
      {
        mode = "n";
        key = "<leader>xx";
        action = "<cmd>q<CR>";
        options.desc = "Close window/menu";
      }

      # Telescope
      {
        mode = "n";
        key = "<leader>ff";
        action = "<cmd>Telescope find_files<CR>";
        options.desc = "Find files";
      }
      {
        mode = "n";
        key = "<leader>fg";
        action = "<cmd>Telescope live_grep<CR>";
        options.desc = "Live grep";
      }
      {
        mode = "n";
        key = "<leader>fb";
        action = "<cmd>Telescope buffers<CR>";
        options.desc = "Find buffers";
      }
      {
        mode = "n";
        key = "<leader>fh";
        action = "<cmd>Telescope help_tags<CR>";
        options.desc = "Help tags";
      }
      {
        mode = "n";
        key = "<leader>fs";
        action = "<cmd>Telescope lsp_document_symbols<CR>";
        options.desc = "Find symbols in current file";
      }
      {
        mode = "n";
        key = "<leader>fS";
        action = "<cmd>Telescope lsp_dynamic_workspace_symbols<CR>";
        options.desc = "Find symbols across workspace";
      }
      {
        mode = "n";
        key = "<leader>d";
        action = "<cmd>lua vim.diagnostic.open_float()<CR>";
        options.desc = "Show diagnostic at cursor";
      }
      {
        mode = "n";
        key = "<leader>dl";
        action = "<cmd>Telescope diagnostics<CR>";
        options.desc = "List all diagnostics";
      }
      {
        mode = "n";
        key = "]d";
        action = "<cmd>lua vim.diagnostic.goto_next()<CR>";
        options.desc = "Next diagnostic";
      }
      {
        mode = "n";
        key = "[d";
        action = "<cmd>lua vim.diagnostic.goto_prev()<CR>";
        options.desc = "Previous diagnostic";
      }

      # File explorer
      {
        mode = "n";
        key = "<leader>e";
        action = "<cmd>Neotree toggle<CR>";
        options.desc = "Toggle file explorer";
      }

      # Terminal
      {
        mode = "n";
        key = "<C-t>";
        action = "<cmd>ToggleTerm<CR>";
        options.desc = "Toggle terminal";
      }
      {
        mode = "t";
        key = "<C-t>";
        action = "<C-\\><C-n><cmd>ToggleTerm<CR>";
        options.desc = "Toggle terminal";
      }
      {
        mode = "t";
        key = "<Esc>";
        action = "<C-\\><C-n>";
        options.desc = "Exit terminal mode";
      }

      # LSP
      {
        mode = "n";
        key = "gd";
        action = "<cmd>lua vim.lsp.buf.definition()<CR>";
        options.desc = "Go to definition";
      }
      {
        mode = "n";
        key = "gr";
        action = "<cmd>lua vim.lsp.buf.references()<CR>";
        options.desc = "Go to references";
      }
      {
        mode = "n";
        key = "gi";
        action = "<cmd>Telescope lsp_implementations<CR>";
        options.desc = "Go to implementation";
      }
      {
        mode = "n";
        key = "<leader>ci";
        action = "<cmd>Telescope lsp_incoming_calls<CR>";
        options.desc = "Find incoming calls (callers)";
      }
      {
        mode = "n";
        key = "<leader>co";
        action = "<cmd>Telescope lsp_outgoing_calls<CR>";
        options.desc = "Find outgoing calls (callees)";
      }
      {
        mode = "n";
        key = "K";
        action = "<cmd>lua vim.lsp.buf.hover()<CR>";
        options.desc = "Hover documentation";
      }
      {
        mode = "n";
        key = "<leader>rn";
        action = "<cmd>lua vim.lsp.buf.rename()<CR>";
        options.desc = "Rename symbol";
      }
      {
        mode = "n";
        key = "<leader>ca";
        action = "<cmd>lua vim.lsp.buf.code_action()<CR>";
        options.desc = "Code action";
      }
      {
        mode = "n";
        key = "<leader>f";
        action = "<cmd>lua vim.lsp.buf.format()<CR>";
        options.desc = "Format file";
      }

      # Git
      {
        mode = "n";
        key = "<leader>gp";
        action = "<cmd>Gitsigns preview_hunk<CR>";
        options.desc = "Preview hunk";
      }
      {
        mode = "n";
        key = "<leader>gb";
        action = "<cmd>Gitsigns blame_line<CR>";
        options.desc = "Blame line";
      }
      # Codeium AI
      {
        mode = "i";
        key = "<C-Tab>";
        action = "<Cmd>call codeium#Accept()<CR>";
        options.desc = "Accept Codeium suggestion";
      }
      {
        mode = "i";
        key = "<C-]>";
        action = "<Cmd>call codeium#CycleCompletions(1)<CR>";
        options.desc = "Next Codeium suggestion";
      }
      {
        mode = "i";
        key = "<C-[>";
        action = "<Cmd>call codeium#CycleCompletions(-1)<CR>";
        options.desc = "Previous Codeium suggestion";
      }
      {
        mode = "i";
        key = "<C-x>";
        action = "<Cmd>call codeium#Clear()<CR>";
        options.desc = "Clear Codeium suggestion";
      }

      # Window/pane splits
      {
        mode = "n";
        key = "<leader>sv";
        action = "<cmd>vsplit<CR>";
        options.desc = "Split vertically";
      }
      {
        mode = "n";
        key = "<leader>sh";
        action = "<cmd>split<CR>";
        options.desc = "Split horizontally";
      }
      # Window/pane navigation
      {
        mode = "n";
        key = "<C-h>";
        action = "<C-w>h";
        options.desc = "Move to left window";
      }
      {
        mode = "n";
        key = "<C-j>";
        action = "<C-w>j";
        options.desc = "Move to bottom window";
      }
      {
        mode = "n";
        key = "<C-k>";
        action = "<C-w>k";
        options.desc = "Move to top window";
      }
      {
        mode = "n";
        key = "<C-l>";
        action = "<C-w>l";
        options.desc = "Move to right window";
      }
    ];

    plugins = {
      # UI
      lualine = {
        enable = true;
      };
      web-devicons = {
        enable = true;
      };

      # File explorer
      neo-tree = {
        enable = true;
        settings = {
          close_if_last_window = true;
          window.width = 30;
        };
      };

      # Fuzzy finder
      telescope = {
        enable = true;
        extensions = {
          fzf-native.enable = true;
        };
      };

      # Terminal
      toggleterm = {
        enable = true;
        settings = {
          direction = "horizontal";
          size = 15;
          open_mapping = "[[<C-t>]]";
        };
      };

      # Syntax highlighting
      treesitter = {
        enable = true;
        settings = {
          highlight.enable = true;
          indent.enable = true;
        };
      };

      # Auto-completion
      cmp = {
        enable = true;
        autoEnableSources = true;

        settings = {
          snippet.expand = "function(args) require('luasnip').lsp_expand(args.body) end";

          mapping = {
            __raw = ''
              cmp.mapping.preset.insert({
                ['<C-Space>'] = cmp.mapping.complete(),
                ['<C-d>'] = cmp.mapping.scroll_docs(-4),
                ['<C-f>'] = cmp.mapping.scroll_docs(4),
                ['<C-e>'] = cmp.mapping.close(),
                ['<CR>'] = cmp.mapping.confirm({ select = true }),
                ['<Tab>'] = cmp.mapping.select_next_item(),
                ['<S-Tab>'] = cmp.mapping.select_prev_item(),
              })
            '';
          };

          sources = [
            {name = "nvim_lsp";}
            {name = "path";}
            {name = "buffer";}
            {name = "luasnip";}
          ];
        };
      };

      cmp-nvim-lsp.enable = true;
      cmp-buffer.enable = true;
      cmp-path.enable = true;
      cmp_luasnip.enable = true;

      luasnip.enable = true;

      windsurf-vim = {
        enable = true;
        settings.bin = "codeium_language_server";
      };

      # LSP
      lsp = {
        enable = true;
        servers = {
          nixd.enable = true;
          gopls.enable = true;
          jsonls.enable = true;
          yamlls.enable = true;
          marksman.enable = true;
          ts_ls.enable = true;
          pyright.enable = true;

          # Web development
          html.enable = true;
          cssls.enable = true;
          tailwindcss.enable = true;
          templ.enable = true;

          # SQL
          sqls.enable = true;
        };
      };

      # Formatting
      conform-nvim = {
        enable = true;
        settings = {
          format_on_save = {
            lsp_fallback = true;
            timeout_ms = 2000;
          };
          formatters_by_ft = {
            nix = ["alejandra"];
            go = ["goimports" "gofmt"];
            json = ["prettier"];
            yaml = ["prettier"];
            markdown = ["prettier"];
            javascript = ["prettier"];
            typescript = ["prettier"];
            python = ["black"];
            html = ["prettier"];
            css = ["prettier"];
            templ = ["templ"];
            sql = ["pg_format"];
          };
        };
      };
      # Git integration
      gitsigns = {
        enable = true;
        settings.current_line_blame = true;
      };

      # Auto pairs
      nvim-autopairs.enable = true;

      # Comments
      comment.enable = true;

      # Indent guides
      indent-blankline.enable = true;

      # Which key (show keybindings)
      which-key.enable = true;

      # Markdown in-buffer rendering
      render-markdown.enable = true;

      # Markdown browser preview (:MarkdownPreview)
      markdown-preview.enable = true;
    };

    extraPackages = with pkgs; [
      # Nix
      alejandra
      nixd

      # Go
      gopls
      gotools # contains goimports, gofmt, etc.
      delve
      templ

      # JSON/YAML/Markdown
      prettier
      vscode-json-languageserver
      yaml-language-server
      marksman

      # Web development
      vscode-langservers-extracted # html, css, eslint, json
      tailwindcss-language-server

      # SQL
      sqls
      pgformatter

      # Python
      black
      pyright

      # General
      ripgrep
      fd
      wl-clipboard
      xclip
    ];
  };
}
