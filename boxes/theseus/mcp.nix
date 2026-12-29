{ config, inputs, lib, pkgs, ... }:
let
  secret = name: config.age.secrets.${name}.path;
  port = name: toString config.services.${name}.port;

  domain = "mcp.beepboop.systems";
  gatePort = 27710;
  servers = {
    anki = { title = "Anki"; does = "review and grade your Anki cards"; port = toString config.services.anki-server.mcp.localPort; token = "anki-mcp-auth"; };
    schoology = { title = "Schoology"; does = "read your courses, grades and messages"; port = port "sgy-mcp"; token = "sgy-mcp-token"; };
    skyward = { title = "Skyward"; does = "read your grades"; port = port "sky-mcp"; token = "sky-mcp-token"; };
    groupme = { title = "GroupMe"; does = "read your GroupMe messages, and send and like as you"; port = port "groupme-mcp"; token = "groupme-mcp-token"; };
  };
in {
  imports = [
    inputs.libschoology.nixosModules.sgy-mcp
    inputs.libskyward.nixosModules.sky-mcp
    inputs.groupme-mcp.nixosModules.groupme-mcp
  ];

  age.secrets = lib.genAttrs [ "sgy-mcp-token" "sky-mcp-token" "groupme-mcp-token" "school-credentials" "groupme-access-token" ]
    (name: { file = ../../secrets/${name}.age; });

  services.sgy-mcp = {
    enable = true; # 127.0.0.1:27711
    tokenFile = secret "sgy-mcp-token";
    credentialsFile = secret "school-credentials"; # signs in by itself when the session ends, at most every 6 hours
  };

  services.sky-mcp = {
    enable = true; # 127.0.0.1:27712
    tokenFile = secret "sky-mcp-token";
    credentialsFile = secret "school-credentials"; # needed: Skyward ends a session after 10 idle minutes
  };

  services.groupme-mcp = {
    enable = true; # 127.0.0.1:27715
    tokenFile = secret "groupme-mcp-token";
    accessTokenFile = secret "groupme-access-token";
    allowSend = true; # the tools `send` and `like` act as you, visibly to others
  };

  systemd.services = lib.mapAttrs (_: names: { restartTriggers = map (n: config.age.secrets.${n}.file) names; }) {
    sgy-mcp = [ "sgy-mcp-token" "school-credentials" ];
    sky-mcp = [ "sky-mcp-token" "school-credentials" ];
    groupme-mcp = [ "groupme-mcp-token" "groupme-access-token" ];
  } // {
    mcp-gate = {
      description = "Public address and sign-in for the MCP servers";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];
      restartTriggers = map (n: config.age.secrets.${n}.file) (lib.unique (lib.mapAttrsToList (_: s: s.token) servers));
      environment.MCP_GATE_CONFIG = pkgs.writeText "mcp-gate.json" (builtins.toJSON {
        listen = "127.0.0.1:${toString gatePort}";
        public_url = "https://${domain}";
        servers = lib.mapAttrs (_: s: { inherit (s) title does; url = "http://127.0.0.1:${s.port}/mcp"; }) servers;
      });
      serviceConfig = {
        ExecStart = lib.getExe inputs.libschoology.packages.${pkgs.stdenv.hostPlatform.system}.mcp-gate;
        LoadCredential = [ "secret:${secret "anki-mcp-auth"}" ]
          ++ lib.mapAttrsToList (name: s: "token-${name}:${secret s.token}") servers;
        Restart = "on-failure";
        RestartSec = 10;
        RestartPreventExitStatus = 2; # wrong settings, like a secret that is still a placeholder

        DynamicUser = true;
        StateDirectory = "mcp-gate"; # who is signed in; tokens are stored hashed
        StateDirectoryMode = "0700";
        UMask = "0077";
        CapabilityBoundingSet = "";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        NoNewPrivileges = true;
        PrivateDevices = true;
        PrivateTmp = true;
        PrivateUsers = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        ProtectSystem = "strict";
        RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = [ "@system-service" "~@privileged @resources" ];
      };
    };
  };

  services.nginx.virtualHosts.${domain} = {
    forceSSL = true;
    enableACME = true;
    http2 = false;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString gatePort}";
      # the gate checks Host
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_buffering off;
        proxy_read_timeout 300s;
        proxy_send_timeout 300s;
        client_max_body_size 1m;
      '';
    };
  };
}
