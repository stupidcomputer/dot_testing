{ pkgs, machines, ... }:
{
  # nixos-rebuild switch --flake .#theseus --target-host deploy@theseus --sudo
  users.users.deploy = {
    isSystemUser = true;
    group = "deploy";
    shell = pkgs.bashInteractive;
    openssh.authorizedKeys.keys = map (m: "restrict ${m.pubkey}") (with machines; [ copernicus hammurabi ]);
  };
  users.groups.deploy = { };

  nix.settings.trusted-users = [ "deploy" ];
  security.sudo.extraRules = [
    {
      users = [ "deploy" ];
      commands = [ { command = "ALL"; options = [ "NOPASSWD" ]; } ];
    }
  ];
}
