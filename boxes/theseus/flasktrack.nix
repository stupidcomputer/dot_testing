{ pkgs, inputs, lib, config, ... }:
let
  flasktrack = pkgs.callPackage "${inputs.flasktrack}/package.nix" { };
  port = 8042;
in {
  age.secrets.flasktrack.file = ../../secrets/flasktrack-secret.age;

  services.postgresql = {
    enable = true;
    ensureDatabases = [ "flasktrack" ];
    ensureUsers = [ { name = "flasktrack"; ensureDBOwnership = true; } ];
  };

  systemd.services.flasktrack = {
    description = "phone location tracker";
    wantedBy = [ "multi-user.target" ];
    after = [ "postgresql.target" "postgresql-setup.service" ];
    requires = [ "postgresql.target" "postgresql-setup.service" ];
    restartTriggers = [ config.age.secrets.flasktrack.file ];
    environment = {
      FLASKTRACK_SECRET_FILE = "%d/secret";
      FLASKTRACK_LISTEN = "127.0.0.1:${toString port}";
      DATABASE_URL = "host=/run/postgresql port=${toString config.services.postgresql.settings.port} dbname=flasktrack user=flasktrack";
      FLASKTRACK_IMPORT = "/run/flasktrack/database.json";
    };
    serviceConfig = {
      ExecStart = lib.getExe flasktrack;
      LoadCredential = "secret:${config.age.secrets.flasktrack.path}";
      User = "flasktrack";
      Group = "flasktrack";
      Restart = "on-failure";
      RestartSec = 5;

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

  users.users.flasktrack = {
    isSystemUser = true;
    group = "flasktrack";
  };
  users.groups.flasktrack = { };

  services.nginx.virtualHosts."flasktrack.beepboop.systems" = {
    forceSSL = true;
    enableACME = true;
    extraConfig = "access_log off;"; # the address is the password
    locations."/".proxyPass = "http://127.0.0.1:${toString port}";
  };
}
