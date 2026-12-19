{ config, ... }:
{
  age.secrets.anki-sync-password.file = ../../secrets/anki-sync-password.age;

  services.anki-sync-server = {
    enable = true;
    address = "127.0.0.1";
    port = 27701;
    users = [
      {
        username = "usr";
        passwordFile = config.age.secrets.anki-sync-password.path;
      }
    ];
  };

  services.nginx.virtualHosts."anki.beepboop.systems" = {
    forceSSL = true;
    enableACME = true;
    http2 = false;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString config.services.anki-sync-server.port}";
      extraConfig = ''
        client_max_body_size 1g;
        proxy_read_timeout 300s;
        proxy_send_timeout 300s;
      '';
    };
  };
}
