{ pkgs, lib, config, machines, ... }:
let
  vaultwardenCopy = "/var/backup/vaultwarden";
  recipients = pkgs.writeText "backup-recipients" (lib.concatMapStrings (m: m.pubkey + "\n") (with machines; [ copernicus hammurabi phone ]));
in {
  age.secrets.fastmail-backup.file = ../../secrets/fastmail-backup.age;

  users.users.backup = {
    isSystemUser = true;
    group = "backup";
    extraGroups = [ "vaultwarden" ];
  };
  users.groups.backup = { };

  services.postgresql.ensureUsers = [ { name = "backup"; } ];
  systemd.services.postgresql-setup.script = lib.mkAfter ''
    psql -tAc 'GRANT pg_read_all_data TO backup'
  '';

  services.vaultwarden.backupDir = vaultwardenCopy;
  systemd.services.backup-vaultwarden.serviceConfig.ExecStartPost = "${pkgs.coreutils}/bin/chmod -R g+rX ${vaultwardenCopy}";
  systemd.timers.backup-vaultwarden.enable = false; # backup.service starts it

  systemd.services.backup = {
    description = "encrypted backup to fastmail";
    after = [ "network-online.target" "postgresql.target" "backup-vaultwarden.service" ];
    wants = [ "network-online.target" ];
    requires = [ "postgresql.target" "backup-vaultwarden.service" ];
    startAt = "04:00";
    path = [ config.services.postgresql.package pkgs.age pkgs.diffutils pkgs.gawk pkgs.gnutar pkgs.rclone pkgs.zstd ];
    environment = {
      PGHOST = "/run/postgresql";
      RECIPIENTS = recipients;
      MAX_FILE_BYTES = lib.mkDefault "200000000"; # fastmail takes 250 MB
      MAX_TOTAL_BYTES = lib.mkDefault "1000000000";
      VAULTWARDEN = vaultwardenCopy;
      RCLONE_CONFIG = "/dev/null";
      RCLONE_CONFIG_FASTMAIL_TYPE = "webdav";
      RCLONE_CONFIG_FASTMAIL_VENDOR = "fastmail";
      RCLONE_CONFIG_FASTMAIL_URL = lib.mkDefault "https://myfiles.fastmail.com/";
    };
    script = builtins.readFile ./backup.sh;
    serviceConfig = {
      Type = "oneshot";
      User = "backup";
      Group = "backup";
      EnvironmentFile = config.age.secrets.fastmail-backup.path;
      LoadCredential = "headscale-noise.key:/var/lib/headscale/noise_private.key";
      TimeoutStartSec = "1h";
      Nice = 10;
      UMask = "0077";
      CapabilityBoundingSet = "";
      NoNewPrivileges = true;
      PrivateDevices = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
    };
  };
  systemd.timers.backup.timerConfig.Persistent = true;
}
