{ config, pkgs, lib, machines, ... }:
let
  exitNodes = [ machines.theseus machines.copernicus ];
in
{
  services.headscale = {
    enable = true;
    port = 8085;
    settings = {
      server_url = "https://hs.beepboop.systems";
      prefixes.allocation = "sequential";
      dns = {
        magic_dns = true;
        # must not be a parent of server_url's host
        base_domain = "ts.beepboop.systems";
        override_local_dns = false;
      };
      database = {
        type = "postgres";
        postgres = {
          host = "/run/postgresql";
          port = config.services.postgresql.settings.port;
          name = "headscale";
          user = "headscale";
        };
      };
    };
  };

  services.postgresql = {
    enable = true;
    ensureDatabases = [ "headscale" ];
    ensureUsers = [ { name = "headscale"; ensureDBOwnership = true; } ];
  };

  systemd.services.headscale = {
    after = [ "postgresql.target" "headscale-to-postgres.service" ];
    requires = [ "postgresql.target" "headscale-to-postgres.service" ];
  };

  systemd.services.headscale-to-postgres = {
    description = "move headscale's database from sqlite to postgresql";
    after = [ "postgresql.target" "postgresql-setup.service" ];
    requires = [ "postgresql.target" "postgresql-setup.service" ];
    path = [ config.services.headscale.package ];
    serviceConfig = {
      Type = "oneshot";
      User = "headscale";
      Group = "headscale";
      StateDirectory = "headscale";
      StateDirectoryMode = "0750";
      UMask = "0077";
      PrivateTmp = true;
      TimeoutStartSec = 120;
    };
    script = ''
      cd /var/lib/headscale
      if [ ! -e db.sqlite ]; then exit 0; fi
      # any command that opens the database makes the tables; without a policy in it, this one then fails
      headscale --config ${config.services.headscale.configFile} --force policy get --bypass-grpc-and-access-database-directly || true
      ${pkgs.python3.withPackages (p: [ p.psycopg ])}/bin/python ${./headscale-to-postgres.py} db.sqlite "host=/run/postgresql dbname=headscale"
      for f in db.sqlite db.sqlite-wal db.sqlite-shm; do
        if [ -e "$f" ]; then mv "$f" "before-postgres.''${f#db.}"; fi
      done
    '';
  };

  systemd.services.headscale-exit-nodes = {
    description = "approve exit nodes in headscale";
    wantedBy = [ "multi-user.target" ];
    requires = [ "headscale.service" ];
    after = [ "headscale.service" ];
    path = [ config.services.headscale.package pkgs.jq ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = 10;
    };
    script = ''
      nodes=$(headscale nodes list -o json)
      for ip in ${lib.escapeShellArgs (map (m: m.ip-addrs.intnet) exitNodes)}; do
        id=$(jq -r --arg ip "$ip" '.[] | select(.ip_addresses | index($ip)) | .id' <<< "$nodes")
        if [ -z "$id" ]; then
          echo "no node with address $ip, skipping" >&2
          continue
        fi
        headscale nodes approve-routes --identifier "$id" --routes "0.0.0.0/0,::/0"
      done
    '';
  };

  services.nginx.virtualHosts."hs.beepboop.systems" = {
    forceSSL = true;
    enableACME = true;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString config.services.headscale.port}";
      proxyWebsockets = true; # required by the tailscale control protocol
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_buffering off;
      '';
    };
  };

  networking.firewall.trustedInterfaces = [ "tailscale0" ];
}
