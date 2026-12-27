# to generate secret:
#   openssl rand -hex 24
#   cd secrets && RULES=agenix-rules.nix agenix -e anki-mcp-auth.age

{ config, inputs, ... }:
let
  domain = "anki-mcp.beepboop.systems";
  cfg = config.services.anki-mcp;
in {
  imports = [ inputs.anki-mcp.nixosModules.default ];

  age.secrets.anki-sync-key.file = ../../secrets/anki-sync-key.age;
  age.secrets.anki-mcp-auth.file = ../../secrets/anki-mcp-auth.age;

  services.anki-mcp = {
    enable = true;
    publicUrl = "https://${domain}";
    endpoint = "http://127.0.0.1:${toString config.services.anki-sync-server.port}";
    username = "usr";
    hkeyFile = config.age.secrets.anki-sync-key.path;
    passwordFile = config.age.secrets.anki-sync-password.path;
    authSecretFile = config.age.secrets.anki-mcp-auth.path;
  };

  services.nginx.virtualHosts.${domain} = {
    forceSSL = true;
    enableACME = true;
    http2 = false;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString cfg.port}";
      # it checks Host against publicUrl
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
