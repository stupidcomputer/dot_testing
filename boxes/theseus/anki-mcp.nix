# Anki by voice from the Claude app (managed/anki-mcp): a claude.ai custom connector at
# https://anki-mcp.beepboop.systems/mcp that quizzes you on due cards and records your grades. It is a sync client of the
# anki-sync-server on this machine (anki.nix), with its own copy of the collection in /var/lib/anki-mcp.
#
# Before the first rebuild, replace the placeholder with a new secret (the service won't start on the placeholder):
#   openssl rand -hex 24                 put it in your password manager; you type it once when connecting Claude
#   cd secrets && RULES=agenix-rules.nix agenix -e anki-mcp-auth.age
# The sync key is the desktop's (anki-sync-key.age). If the server rejects it, the password logs in instead.
# To test: sudo systemctl stop anki-mcp; sudo anki-mcp-ctl check; sudo systemctl start anki-mcp
{ config, inputs, ... }:
let
  domain = "anki-mcp.beepboop.systems";
  cfg = config.services.anki-mcp;
in {
  imports = [ inputs.anki-mcp.nixosModules.default ];

  # anki-sync-password is declared in anki.nix; systemd hands all three to the service as credentials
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
