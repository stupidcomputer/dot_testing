# Fusion (managed/fusion) on theseus, next to the Gitea and Vaultwarden that already live here.
# https://fusion.beepboop.systems; sign-in is through git.beepboop.systems (OAuth2), only stupidcomputer may sign in.
#
# Before the first rebuild: DNS fusion.beepboop.systems -> theseus (for ACME), an OAuth2 app on Gitea
# (confidential, redirect URI https://fusion.beepboop.systems/auth/callback), and the three agenix secrets below
# filled in (they hold a placeholder until then):
#   agenix -e fusion-gitea-client-id.age       the app's client id
#   agenix -e fusion-gitea-client-secret.age   the app's client secret
#   agenix -e fusion-gitea-bot-token.age       a Gitea token for Fusion's own Gitea user, `fusion`
# (from secrets/, RULES=agenix-rules.nix). systemd hands them to fusion.service as credentials (root-readable is
# enough; the fusion user never reads the files itself).
{ config, lib, pkgs, inputs, machines, ... }:
let
  domain = "fusion.beepboop.systems";
  fusion = config.services.fusion;
in {
  imports = [ inputs.fusion.nixosModules.default ];

  age.secrets = lib.genAttrs [ "fusion-gitea-client-id" "fusion-gitea-client-secret" "fusion-gitea-bot-token" "fusion-vaultwarden" ]
    (name: { file = ../../secrets/${name}.age; });

  services.fusion = {
    enable = true;
    hostName = domain;
    # the vhost is below, in theseus' style: Fusion's own reverseProxy turns on nginx's recommended* settings for
    # every vhost here (gitea.nix sets its proxy headers by hand, they'd be sent twice) and wants port 443 (sslh)
    reverseProxy.enable = false;
    credentialFiles.gitea-client-id = config.age.secrets.fusion-gitea-client-id.path;
    gitea.clientSecretFile = config.age.secrets.fusion-gitea-client-secret.path;
    gitea.botTokenFile = config.age.secrets.fusion-gitea-bot-token.path;
    backup.enable = true; # nightly to /var/backup/fusion (SQLite online backup and state files)
    # /org/ reads stupidcomputer/org straight from gitea's repository on this machine (fusion joins the gitea group,
    # read-only): no clone, no fetch. Edits, capture and agent PRs are commits gitea makes through its API.
    org.localGiteaRepos = true;
    # Fusion's top bar on git.beepboop.systems' pages too: installs two templates into gitea's custom dir before
    # gitea starts (gitea restarts when they change). If Fusion is down, gitea shows its own navbar after 8 s.
    giteaHeader.enable = true;
    settings = {
      gitea = {
        url = "https://git.beepboop.systems";
        client_id_file = "%d/gitea-client-id";
        allowed_login = "stupidcomputer";
      };
      ledger.timezone = "America/Chicago";

      # the OpenAI-compatible endpoint (/v1) agents and runs use. API keys go into Fusion's secret store, not here:
      #   fusion-ctl secret set openrouter/api-key       (on theseus; paste the key)
      router = {
        default_model = "fast";
        backends = {
          openrouter = { };
          # copernicus' ollama over the tailnet (needs services.ollama there, listening on its tailnet address);
          # priced by wall time
          ollama = {
            url = "http://${machines.copernicus.ip-addrs.intnet}:11434/v1";
            usd_per_hour = "0.10";
          };
        };
        # OpenRouter model ids as listed on 2026-12-22; descriptions carry $/Mtok in/out from that day (the ledger
        # records what OpenRouter actually charges). All of these support tool calls.
        aliases = {
          fast = { backend = "openrouter"; model = "qwen/qwen4-35b-a3b"; description = "default: Qwen 4 35B-A3B, cheap and quick ($0.02/$0.15)"; };
          smart = { backend = "openrouter"; model = "anthropic/claude-sonnet-5.6"; description = "hard problems: Claude Sonnet 5.6 ($2/$10)"; };
          local = { backend = "ollama"; model = "qwen2.5-coder:7b"; description = "copernicus, nothing leaves home"; };

          qwen = { backend = "openrouter"; model = "qwen/qwen4-max"; description = "Qwen 4 Max ($1.43/$4.28)"; };
          qwen-coder = { backend = "openrouter"; model = "qwen/qwen3-coder-next"; description = "Qwen3 Coder Next ($0.12/$0.80)"; };
          deepseek = { backend = "openrouter"; model = "deepseek/deepseek-v4.1-flash-1214"; description = "DeepSeek V4.1 Flash ($0.03/$0.46)"; };
          kimi = { backend = "openrouter"; model = "moonshotai/kimi-k3.1-pro"; description = "Kimi K3.1 Pro ($0.23/$8.99)"; };
          glm = { backend = "openrouter"; model = "z-ai/glm-5.4"; description = "GLM 5.4 ($1.40/$4.40)"; };
          mistral = { backend = "openrouter"; model = "mistralai/mistral-5-flash"; description = "Mistral 5 Flash ($0.08/$0.24)"; };
          gemini = { backend = "openrouter"; model = "google/gemini-helium"; description = "Gemini Helium ($1.50/$7.50)"; };
          gpt = { backend = "openrouter"; model = "openai/gpt-6.2-sol"; description = "GPT-6.2 Sol ($2/$10)"; };
        };
      };

      # machines Fusion hands work to over ssh (user fusion-runner). Each needs inputs.fusion.nixosModules.runner
      # with Fusion's key (fusion-ctl runners pubkey), then `fusion-ctl runners trust <name>` once; until then
      # /runners/ shows it unreachable. Work avoids whichever machine you're using.
      runners.machines = {
        copernicus = {
          host = machines.copernicus.ip-addrs.intnet;
          labels = [ "x86_64-linux" "ollama" "claude-code" ];
          usd_per_cpu_hour = "0"; # free: your own machines
          max_runs = 4;
        };
        kant = {
          host = machines.kant.ip-addrs.intnet;
          labels = [ "x86_64-linux" "claude-code" ];
          usd_per_cpu_hour = "0"; # free: your own machines
          max_runs = 2;
          dedicated = true; # auxiliary computation only: never "in use" (needs fusion 45ded86+)
        };
      };

      # /org/: the org repo, read with your Emacs settings (read as Lisp, never run). The `fusion` user needs
      # write on the org repo (web edits are commits, agent edits are PRs) and read on managed/dot_testing.
      org = {
        repo = "stupidcomputer/org";
        branch = "main";
        init_el = "gitea:managed/dot_testing/config/emacs/init.el";
        extra_settings = [ "gitea:managed/dot_testing/config/emacs/lisp/u-org.el" ];
      };
      # Fusion acts on Gitea as the `fusion` user (the bot token above): new repos for pipelines go there, and it
      # needs write access (collaborator) on any repo it should push to, e.g. the org repo or integration repos
      dispatch = {
        repo_owner = "fusion";
        author_name = "Fusion";
        author_email = "fusion@beepboop.systems";
      };
      # host-only cookie and integrations under /i/<name>/ until the cookie-domain question is answered
    };

    # Secrets come from the Vaultwarden on this machine (vaultwarden.nix, bitwarden.beepboop.systems): Fusion signs in as
    # its own vault account and reads only the items shared into the organization "Fusion", collection "Fusion".
    # Until that account exists and fusion-vaultwarden.age holds its credentials, /secrets/ shows the vault as failing
    # and nothing that needs a secret works (the service itself still starts). One-time steps, docs/DEPLOY.md
    # "Secrets in Vaultwarden" 1-6, in the web vault: Fusion's account (invite it from /admin, signups are off) + its
    # API key, org + collection "Fusion", invite and confirm the account, share the items (openrouter/api-key, item
    # `schoology` with hidden field credentials, item `skyward` with field credentials; never a session). Then
    #   agenix -e fusion-vaultwarden.age      client_id = "user.…"  client_secret = "…"  password = "…"
    vaultwarden = {
      enable = true;
      url = "http://127.0.0.1:8000"; # same machine; nginx in front is only for browsers
      credentialsFile = config.age.secrets.fusion-vaultwarden.path;
    };
    # read-only Schoology and Skyward views (/i/schoology/, /i/skyward/); they sign in by themselves with the vault's
    # credentials.toml items. If Schoology's sign-in is challenged: paste `sgy login`'s session.json on its Sign-in page.
    # School Gmail and Drive (/i/gmail/, /i/gdrive/) need no vault item: run integrations/gdrive/gdrive_login.py on a
    # computer with a screen and paste its output on both Sign-in pages. Only you can send mail or change files; agents read.
    integrations = {
      schoology.package = inputs.fusion.packages.${pkgs.stdenv.hostPlatform.system}.integration-schoology;
      skyward.package = inputs.fusion.packages.${pkgs.stdenv.hostPlatform.system}.integration-skyward;
      gmail.package = inputs.fusion.packages.${pkgs.stdenv.hostPlatform.system}.integration-gmail;
      gdrive.package = inputs.fusion.packages.${pkgs.stdenv.hostPlatform.system}.integration-gdrive;
    };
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
