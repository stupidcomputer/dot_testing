{ config, inputs, lib, pkgs, ppkgs, ... }:
let
  cfg = config.services.ryande;
in {
  imports = [];

  options.services.ryande = {
    enable = lib.mkEnableOption "ryande";
    username = lib.mkOption {
      default = "usr";
      description = "Change the username for the user";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = with pkgs; [
      ppkgs.st
      ppkgs.dmenu
      ppkgs.utils
      ppkgs.rebuild
      scrcpy
      sox
      inputs.llm-agents.packages."x86_64-linux".claude-code
      inputs.liborg.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
    nix.settings = {
      trusted-users = [
        "usr"
      ];
      download-buffer-size = 10000000000;
    };

    age.secrets.school-wifi-network-name = {
      file = ./../secrets/school-wifi-network-name.age;
      path = "/etc/network-information/school-wifi-network-name";
      mode = "0444"; 
    };

    age.secrets.home-wifi-network-name = {
      file = ./../secrets/home-wifi-network-name.age;
      path = "/etc/network-information/home-wifi-network-name";
      mode = "0444"; 
    };

    security.pam.services.xscreensaver.enable = true;

    # FIXME: librewolf seems to be not very well maintained
    # follow up on this and perhaps throw my hat in the ring
    nixpkgs.config.permittedInsecurePackages = [
      "librewolf-152.0-1"
      "librewolf-bin-152.0-1"
      "librewolf-bin-unwrapped-152.0-1"
    ];

    fonts.packages = with pkgs; [
      corefonts
      dina-font
      fantasque-sans-mono
      fira-code
      fira-code-symbols liberation_ttf
      mplus-outline-fonts.githubRelease
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-color-emoji
      proggyfonts
      vista-fonts
    ];

    # this is required for home-manager to share window managers to ly
    environment.pathsToLink = [ "/share/applications" "/share/xdg-desktop-portal" ];

    # make /dev/uinput available to users with group input
    boot.kernelModules = [ "uinput" ];
    services.udev.extraRules = ''
      KERNEL=="uinput", GROUP="input", MODE="0660"
    '';

    # enable syncthing
    systemd.user.services.syncthing = {
      enable = true;
      description = "start syncthing on network startup";
      after = [ "network.target" ];
      wantedBy = [ "default.target" ];

      unitConfig.conditionUser = "usr";
      serviceConfig = {
        ExecStart = "${pkgs.syncthing}/bin/syncthing";
        Restart = "on-failure";
        RestartSec = "3";
      };
    };

    systemd.user.services.hledger-web = {
      enable = true;
      description = "start hledger-web";

      unitConfig.conditionUser = "usr";
      serviceConfig = {
        ExecStart = "${pkgs.hledger-web}/bin/hledger-web -f /home/usr/org/ledger/main.ledger --serve";
        Restart = "on-failure";
        RestartSec = "3";
      };
    };

    security.rtkit.enable = true;
    services = {
      pulseaudio.enable = false;
      pipewire = {
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;
      };

      # configure printing
      printing.enable = true;
      avahi = {
        enable = true;
        nssmdns4 = true;
        openFirewall = true;
      };

      # xorg/graphical environment
      displayManager.ly.enable = true;
      xserver = {
        windowManager.i3.enable = true;
        enable = true;
        xkb = {
          layout = "us";
          variant = "";
        };
      };
    };

    i18n = {
      defaultLocale = "en_US.UTF-8";
      extraLocaleSettings = {
        LC_ADDRESS = "en_US.UTF-8";
        LC_IDENTIFICATION = "en_US.UTF-8";
        LC_MEASUREMENT = "en_US.UTF-8";
        LC_MONETARY = "en_US.UTF-8";
        LC_NAME = "en_US.UTF-8";
        LC_NUMERIC = "en_US.UTF-8";
        LC_PAPER = "en_US.UTF-8";
        LC_TELEPHONE = "en_US.UTF-8";
        LC_TIME = "en_US.UTF-8";
      };
    };
    console = {
      font = "Lat2-Terminus16";
      keyMap = "us";
    };
    time.timeZone = "America/Chicago";

    environment.etc = {
      "profile.local" = {
        text = "source /home/${cfg.username}/.config/bash/profile";
      };
      "bashrc.local" = {
        text = "source /home/${cfg.username}/.config/bash/bashrc";
      };
    };

    age = {
      secrets = {
        aerc-account-config = {
          file = ../secrets/aerc-account-config.age;
          mode = "600";
          owner = cfg.username;
          group = "users";
        };
        anki-sync-key = {
          file = ../secrets/anki-sync-key.age;
          mode = "600";
          owner = cfg.username;
          group = "users";
        };
      };
    };

    system.userActivationScripts.copyAercAuthentication = {
      text = ''
        mkdir -p /home/${cfg.username}/.config/aerc
        ${pkgs.coreutils}/bin/ln -sf ${config.age.secrets.aerc-account-config.path} /home/${cfg.username}/.config/aerc/accounts.conf
      '';
    };

    users.users."${cfg.username}" = {
      isNormalUser = true;
      extraGroups = [
        "adbusers"
        "audio"
        "i2c"
        "input"
        "networkmanager"
        "vboxusers"
        "video"
        "wheel"
        "wireshark"
      ];
      initialPassword = "usr";
    };

    programs.gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
    };

    home-manager.backupFileExtension = "hm-bak";
    home-manager.users."${cfg.username}" = {
      imports = [
        ./i3pystatus.nix
        inputs.pw.homeManagerModules.default
      ];
      home.username = cfg.username;
      home.homeDirectory = "/home/${cfg.username}";

      home.packages = with pkgs; [
        # media manipulation
        musescore
        kdePackages.kdenlive
        gimp

        # minecraft
        (prismlauncher.override {
          additionalPrograms = [ pkgs.libnotify ];
        })

        # xorg utilities
        xset
        setxkbmap
        xcape
        xclip
        x11vnc
        xwallpaper
        xdotool
        tigervnc
        i3-swallow
        arandr
        warpd
        sxiv

        # other stuff
        ncpamixer
        bluetuith
        kid3-cli
        hledger
        hledger-web
        hledger-ui
        wireplumber

        # nix utilities
        nixpkgs-review
        nix-update
        # terminal utilities
        age
        cryptsetup
        curl
        dig
        dmidecode
        ffmpeg-full
        fzy
        htop
        imagemagick
        jq
        kjv
        man-pages
        mdadm
        nmap
        openhue-cli
        pciutils
        peaclock
        poppler-utils
        python3
        qpdf
        ranger
        rsync
        tmux
        tree
        unzip
        usbutils
        yt-dlp
        ical2orgpy
        texliveFull
        android-tools
        git-annex
      ];

      fonts.fontconfig = {
        enable = true;
        antialiasing = true;
      };

      services.picom.enable = true;
      services.redshift = {
        enable = true;
        latitude = 35.9;
        longitude = -86.9;
        temperature.day = 6500;
        temperature.night = 2200;
      };
      programs.mpv.enable = true;
      programs.feh.enable = true;

      programs.i3pystatus = {
        enable = true;
        configuration = builtins.readFile ../config/i3pystatus/config.py;
      };
      xdg.configFile."i3/config".text = builtins.readFile ../config/i3/config;

      programs.librewolf = {
        enable = true;
        package = pkgs.librewolf-bin;
        profiles.default = {
          id = 0;
          extensions.packages = with inputs.firefox-addons.packages.${pkgs.stdenv.hostPlatform.system}; [
            multi-account-containers
            tree-style-tab
            tridactyl
            ublock-origin
          ];
        };

        nativeMessagingHosts = with pkgs; [ tridactyl-native ];
      };

      programs.htop.enable = true;
      programs.emacs = {
        enable = true;
        extraPackages = epkgs: with epkgs; [
          anki-editor
          auctex
          company
          evil
          evil-collection
          gruvbox-theme
          helm
          htmlize
          ledger-mode
          lsp-mode
          lsp-ui
          magit
          nix-mode
          org-drill
          org-evil
          org-journal
          pdf-tools
          projectile
          python-mode
          use-package
          vterm
          yasnippet
        ] ++ [
          # org support packages
          pkgs.ghostscript
          pkgs.gnuplot

          # lsp
          pkgs.lua-language-server
          pkgs.nixd
          pkgs.texlab
          pkgs.python313Packages.python-lsp-server
        ];
      };
      home.file.".emacs.d/init.el".source =  ../config/emacs/init.el;
      home.file.".emacs.d/early-init.el".source =  ../config/emacs/early-init.el;
      home.file.".emacs.d/lisp".source = ../config/emacs/lisp;

      home.file.".config/user-dirs.dirs".text = ''
XDG_DESKTOP_DIR="$HOME/temp"
XDG_PUBLICSHARE_DIR="$HOME/temp"
XDG_DOCUMENTS_DIR="$HOME/org"
XDG_MUSIC_DIR="$HOME/media/music"
XDG_PICTURES_DIR="$HOME/media/photos"
XDG_VIDEOS_DIR="$HOME/media/videos"
XDG_DOWNLOAD_DIR="$HOME/down"
XDG_TEMPLATES_DIR="$HOME/temp"
'';

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "text/html" = "librewolf.desktop";
          "text/xml" = "librewolf.desktop";
          "x-scheme-handler/http" = "librewolf.desktop";
          "x-scheme-handler/https" = "librewolf.desktop";
          "x-scheme-handler/about" = "librewolf.desktop";
          "x-scheme-handler/unknown" = "librewolf.desktop";
        };
      };

      programs.rbw = {
        enable = true;
        settings = {
          base_url = "https://bitwarden.beepboop.systems";
          email = "bit@beepboop.systems";
          pinentry = pkgs.pinentry-curses;
        };
      };

      programs.pw = {
        enable = true;
        settings = {
          server = "https://bitwarden.beepboop.systems";
          email = "bit@beepboop.systems";
          terminal = "st -c st_floating -e";
          ssh_host = "theseus";
        };
        extraPackages = [ pkgs.xclip pkgs.libnotify ];
      };

      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings."*" = { };
        extraConfig = builtins.readFile ../config/ssh/sshrc;
      };

      programs.cmus = {
        enable = true;
        extraConfig = ''
set show_current_bitrate=true
set pause_on_output_change=true
set status_display_program=cmus-status-update
        '';
      };

      programs.bash.enable = true;
      xdg.configFile = {
        "bash/bashrc".text = builtins.readFile ../config/bash/bashrc;
        "bash/profile".text = builtins.readFile ../config/bash/profile;
      };

      programs.chromium = {
        enable = true;
        package = pkgs.brave;
      };

      programs.qutebrowser = {
        enable = true;
      };

      programs.git = {
        enable = true;
      };
      xdg.configFile."git/config".text = builtins.readFile ../config/git/config;
      programs.gh = {
        enable = true;
        gitCredentialHelper.enable = false;
      };

      programs.anki = {
        enable = true;
        addons = with pkgs.ankiAddons; [
          anki-connect
        ];
        # keyFile wants anki's sync key (hkey), not the account password
        profiles."User 1".sync = {
          url = "https://anki.beepboop.systems";
          username = "usr";
          keyFile = config.age.secrets.anki-sync-key.path;
        };
      };

      programs.neovim = {
        enable = true;
        withRuby = true;
        withPython3 = true;
        initLua = ''
          vim.g.liborg_path = "${inputs.liborg-nvim.packages.${pkgs.stdenv.hostPlatform.system}.default}"
        '' + builtins.readFile ../config/nvim/init.lua;
        extraPackages = with pkgs; [
          lua-language-server
          texlab
          python313Packages.python-lsp-server
          nixd
        ];
      };

      home.file.".config/liborg/config.toml".text = ''
        agenda_files = ["~/org"]

        [config]
        todo_sequences = [["TODO(t)", "IN-PROGRESS(i)", "|", "DONE(d)", "WONT-DO(w)", "OBE(o)", "DUE-PASSED(p)"]]
      '';

      home.file.".config/nvim/colors/earth.vim" = {
        source = ../config/nvim/colors/earth.vim;
      };

      home.file.".config/picom/shader.glsl" = {
        source = ./shader.glsl;
      };

      programs.aerc = {
        enable = true;
        extraConfig = builtins.readFile ../config/aerc/aerc.conf;
        extraBinds = builtins.readFile ../config/aerc/binds.conf;
      };

      programs.sioyek = {
        enable = true;
      };

      services.xscreensaver.enable = true;

      home.file.".config/python/pythonrc.py".text = builtins.readFile ../config/python/pythonrc.py;
    };
  };
}
