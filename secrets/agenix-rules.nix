let
  machines = import ../common/machines.nix;

  all = with machines; [
    copernicus.pubkey
    hammurabi.pubkey
    theseus.pubkey
  ];

  vnc = with machines; [
    copernicus.pubkey
    hammurabi.pubkey
    kant.pubkey
  ];
in {
  # mailserver
  "mailaccount.age".publicKeys = all;

  "hammurabi-configuration.age".publicKeys = all;

  # networkmanager
  "nm-home-net-config.age".publicKeys = all;

  # router configuration
  "r8000-config.cfg.age".publicKeys = all;

  # vaultwarden
  "vaultwarden-secret.age".publicKeys = all;

  # aerc
  "aerc-account-config.age".publicKeys = all;

  # flasktrack secret
  "flasktrack-secret.age".publicKeys = all;

  # flagman settings
  "flagman-env.age".publicKeys = all;

  # home/school wifi network names
  "school-wifi-network-name.age".publicKeys = all;
  "home-wifi-network-name.age".publicKeys = all;

  # anki sync server password (theseus)
  "anki-sync-password.age".publicKeys = all;
  # anki sync key (hkey) for the desktop client, derived from the password
  "anki-sync-key.age".publicKeys = all;
  # what you type on anki-mcp.beepboop.systems when connecting Claude (boxes/theseus/anki-mcp.nix)
  "anki-mcp-auth.age".publicKeys = all;

  # initial gitea admin password (theseus)
  "gitea-admin-password.age".publicKeys = all;

  # MCP servers on theseus (boxes/theseus/mcp.nix): the tokens their clients send (random)
  "sgy-mcp-token.age".publicKeys = all;
  "sky-mcp-token.age".publicKeys = all;
  "groupme-mcp-token.age".publicKeys = all;
  # what they sign in with: TOML with username and password; a GroupMe access token
  "school-credentials.age".publicKeys = all;
  "groupme-access-token.age".publicKeys = all;

  # x11vnc password (vnc.nix)
  "vnc-passwd.age".publicKeys = vnc;

  # app password for sending backups (theseus)
  "fastmail-backup.age".publicKeys = all;
}
