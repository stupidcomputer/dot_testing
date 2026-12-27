{ pkgs, lib, machines, ... }:
{
  imports = [
    ./hardware-configuration.nix
    ../../common/bootstrap.nix
    ../../common/tailscale.nix

    ./anki.nix
    ./anki-mcp.nix
    ./backup.nix
    ./calendar-sync.nix
    ./deploy.nix
    ./flagman.nix
    ./flasktrack.nix
    ./gitea.nix
    ./headscale.nix
    ./mcp.nix
    ./nginx.nix
    ./ssh.nix
    ./sslh.nix
    ./syncthing.nix
    ./vaultwarden.nix
  ];

  age.identityPaths = [ "/home/usr/.ssh/id_ed25519" ];

  nix = {
    optimise = {
      automatic = true;
      dates = [ "02:30" ];
    };
    gc = {
      automatic = true;
      dates = "03:15";
      options = "-d";
    };
    settings.trusted-users = [ "@wheel" ];
  };
  services.nginx.virtualHosts = lib.genAttrs [
    "beepboop.systems" "tools.beepboop.systems" "intnet.beepboop.systems"
    "bit.beepboop.systems" "bitwarden.beepboop.systems" "calendars.beepboop.systems"
    "flagmanager.net" "flasktrack.beepboop.systems" "hs.beepboop.systems"
  ] (_: { http2 = false; });

  # exit node
  services.tailscale = {
    useRoutingFeatures = "server";
    extraSetFlags = [ "--advertise-exit-node" ];
  };

  services.journald.extraConfig = ''
    SystemMaxUse=200M
  '';

  time.timeZone = "America/Chicago";

  i18n.defaultLocale = "en_US.UTF-8";
  console = {
    font = "Lat2-Terminus16";
    keyMap = "us";
  };

  environment.systemPackages = with pkgs; [
    python3
    curl
    htop
    git
    tree
    dig
    neovim
    tmux

    syncthing
  ];

  system = {
    stateVersion = "25.11"; # don't change this, lol
  };

  # no home-manager here
  systemd.tmpfiles.rules = lib.concatMap ({ user, home }: [
    "L+ ${home}/.bashrc - ${user} - - ${../../config/bash/bashrc}"
    "L+ ${home}/.bash_profile - ${user} - - ${../../config/bash/profile}"
  ]) [
    { user = "usr"; home = "/home/usr"; }
    { user = "root"; home = "/root"; }
  ];

  boot.loader = {
    grub.enable = true;
    grub.device = "/dev/vda";
  };

  users.users.usr = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
  };

  networking = {
    usePredictableInterfaceNames = false;
    hostName = "theseus";

    firewall = {
      enable = true;
      interfaces = {
        eth0 = {
          allowedTCPPorts = [ 80 443 ];
        };
      };
    };
    nameservers = [ "1.1.1.1" "1.0.0.1" ];

    # theseus doesn't use MagicDNS, but needs these for ssh -J
    hosts = {
      ${machines.copernicus.ip-addrs.intnet} = [ "copernicus" "copernicus.ts.beepboop.systems" ];
      ${machines.hammurabi.ip-addrs.intnet} = [ "hammurabi" "hammurabi.ts.beepboop.systems" ];
    };
  };
}
