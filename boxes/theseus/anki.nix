{ config, inputs, ... }:
let
  secrets = [ "anki-sync-password" "anki-mcp-auth" ];
in {
  imports = [ inputs.anki-server.nixosModules.default ];

  age.secrets.anki-sync-password.file = ../../secrets/anki-sync-password.age;
  age.secrets.anki-mcp-auth.file = ../../secrets/anki-mcp-auth.age;

  services.anki-server = {
    enable = true;
    users = [
      {
        username = "usr";
        passwordFile = config.age.secrets.anki-sync-password.path;
        mcpSecretFile = config.age.secrets.anki-mcp-auth.path;
      }
    ];
    mcp.localPort = 27702;
    nginx.virtualHost = "anki.beepboop.systems";
  };

  systemd.services.anki-server.restartTriggers = map (n: config.age.secrets.${n}.file) secrets;

  services.nginx.virtualHosts."anki.beepboop.systems" = {
    forceSSL = true;
    enableACME = true;
    http2 = false;
  };
}
