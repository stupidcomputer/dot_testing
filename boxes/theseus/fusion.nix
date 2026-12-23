# Fusion (managed/fusion) on theseus, next to the Gitea and Vaultwarden that already live here.
# https://fusion.beepboop.systems; sign-in is through git.beepboop.systems (OAuth2), only stupidcomputer may sign in.
#
# Before the first rebuild with this file (root-only files, outside the store; see Fusion's docs/DEPLOY.md):
#   - DNS: fusion.beepboop.systems -> theseus (for ACME)
#   - an OAuth2 app on Gitea (Settings -> Applications, confidential), redirect URI
#     https://fusion.beepboop.systems/auth/callback:
#       /etc/fusion/gitea-client-id, /etc/fusion/gitea-client-secret
#   - a Gitea token for the bot account `managed`: /etc/fusion/gitea-bot-token
#   (install -d -m 700 /etc/fusion; install -m 600 ... ; fusion.service won't start without them)
{ config, lib, pkgs, inputs, ... }:
let
  domain = "fusion.beepboop.systems";
  fusion = config.services.fusion;
in {
  imports = [ inputs.fusion.nixosModules.default ];

  services.fusion = {
    enable = true;
    hostName = domain;
    # the vhost is below, in theseus' style: Fusion's own reverseProxy turns on nginx's recommended* settings for
    # every vhost here (gitea.nix sets its proxy headers by hand, they'd be sent twice) and wants port 443 (sslh)
    reverseProxy.enable = false;
    credentialFiles.gitea-client-id = "/etc/fusion/gitea-client-id";
    gitea.clientSecretFile = "/etc/fusion/gitea-client-secret";
    gitea.botTokenFile = "/etc/fusion/gitea-bot-token";
    backup.enable = true; # nightly to /var/backup/fusion (SQLite online backup + org clone)
    settings = {
      gitea = {
        url = "https://git.beepboop.systems";
        client_id_file = "%d/gitea-client-id";
        allowed_login = "stupidcomputer";
      };
      ledger.timezone = "America/Chicago";
      # host-only cookie and integrations under /i/<name>/ until the cookie-domain question is answered
    };

    # later, each once its secrets exist (Fusion's NEEDS_HUMAN list):
    # vaultwarden = {   # bitwarden.beepboop.systems (vaultwarden.nix); Fusion's own account + org "Fusion"
    #   enable = true;
    #   url = "http://127.0.0.1:8000";
    #   credentialsFile = "/etc/fusion/vaultwarden.toml";
    # };
    # integrations = {
    #   schoology.package = inputs.fusion.packages.${pkgs.stdenv.hostPlatform.system}.integration-schoology;
    #   skyward.package = inputs.fusion.packages.${pkgs.stdenv.hostPlatform.system}.integration-skyward;
    # };
    # giteaHeader.enable = true;   # the shared header on git.beepboop.systems' pages
  };

  services.nginx.virtualHosts.${domain} = let
    upstream = "http://${fusion.host}:${toString fusion.port}";
    headers = ''
      proxy_set_header Host $host;
      proxy_set_header X-Real-IP $remote_addr;
      proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
      proxy_set_header X-Forwarded-Proto $scheme;
      client_max_body_size 64m;
    '';
  in {
    forceSSL = true;
    enableACME = true;
    http2 = false;
    locations."/" = { proxyPass = upstream; extraConfig = headers; };
    # the router (/v1/): streamed completions, runs' live logs, the MCP gateway
    locations."/v1/" = {
      proxyPass = upstream;
      extraConfig = headers + ''
        proxy_buffering off;
        proxy_cache off;
        proxy_read_timeout 1h;
        proxy_send_timeout 1h;
      '';
    };
    extraConfig = ''
      add_header Strict-Transport-Security "max-age=31536000" always;
    '';
  };
}
