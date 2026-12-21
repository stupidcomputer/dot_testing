{ config, lib, ... }:
let
  domain = "git.beepboop.systems";
  cfg = config.services.gitea.settings;
  admin = {
    username = "administrator";
    email = "ryan@beepboop.systems"; # matches git commits, so gitea links them
  };
in {
  age.secrets.gitea-admin-password = {
    file = ../../secrets/gitea-admin-password.age;
    owner = "gitea";
  };

  services.gitea = {
    enable = true;
    settings = {
      server = {
        ROOT_URL = "https://${domain}/";
        HTTP_ADDR = "127.0.0.1";
        HTTP_PORT = 3000;
        SSH_PORT = 443; # sslh forwards ssh on 443 to the system sshd
      };
      service = {
        # accounts can only be made by an admin
        DISABLE_REGISTRATION = true;
        # nothing (repos, users, explore page) is visible without logging in
        REQUIRE_SIGNIN_VIEW = true;
      };
      session.COOKIE_SECURE = true;
    };
  };

  # make the first admin account. does nothing once any admin exists, so changing
  # the secret later won't change the password
  systemd.services.gitea.preStart = lib.mkAfter ''
    admins=$(gitea admin user list --admin)
    if ! grep -qE '^[0-9]+ ' <<< "$admins"; then
      password=$(< ${config.age.secrets.gitea-admin-password.path})
      gitea admin user create --admin \
        --username ${lib.escapeShellArg admin.username} \
        --email ${lib.escapeShellArg admin.email} \
        --password "$password" \
        --must-change-password=false
    fi
  '';

  services.nginx.virtualHosts.${domain} = {
    forceSSL = true;
    enableACME = true;
    http2 = false;
    locations."/" = {
      proxyPass = "http://${cfg.server.HTTP_ADDR}:${toString cfg.server.HTTP_PORT}";
      extraConfig = ''
        client_max_body_size 1g; # large pushes over https
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
      '';
    };
  };
}
