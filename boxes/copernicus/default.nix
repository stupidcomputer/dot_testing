{ pkgs, ppkgs, inputs, unstable, lib, machines, ...}:
{
  imports = [
    ./hardware-configuration.nix
    ../../common/ryande.nix
    ../../common/bootstrap.nix
    ../../common/tailscale.nix
    ../../common/vnc.nix
    ./agenix.nix
    ./sshd.nix
    ../../common/fusion-runner.nix
#    ./sunshine.nix
  ];

  # exit node; "both" because it may also use theseus as one
  services.tailscale = {
    useRoutingFeatures = "both";
    extraSetFlags = [ "--advertise-exit-node" ];
  };

  services.ryande.enable = true;

  programs.nix-ld.enable = true;

  nix.settings = {
    cores = 16;
    max-jobs = 24;
  };
#  nixpkgs.config.cudaSupport = true;

  environment.systemPackages = with pkgs; [
    moonlight-qt
    ddcutil
    audio-sharing
    rclone
  ];

  virtualisation.virtualbox.host.enable = true;
  virtualisation.virtualbox.host.package = unstable.virtualbox;
  boot.kernelParams = [ "kvm.enable_virt_at_load=0" ]; # virtualbox doesn't like kvm

  hardware.bluetooth = {
    enable = true;
    settings = {
      General = {
        Enable = "Source,Sink,Media,Socket";
      };
    };
  };

  boot.loader = {
    efi = {
      canTouchEfiVariables = true;
      efiSysMountPoint = "/boot";
    };
    grub = {
      efiSupport = true;
      device = "nodev";
    };
  };

  services.pipewire = {
    enable = true;
    extraConfig.pipewire = {
      "properties" = {
        default.clock.allowed-rates = [ 44100 48000 96000 ];
        "log.level" = 4;
        "default.clock.quantum" = 256;
        "default.clock.min-quantum" = 256;
        "default.clock.max-quantum" = 256;
      };
    };
    alsa = {
      enable = true;
      support32Bit = true;
    };
    pulse.enable = true;
  };

  powerManagement.cpuFreqGovernor = "performance";

  services.resolved = {
    enable = true;
    settings.Resolve.FallbackDNS = [ "1.0.0.1" ];
  };

  networking = {
    hostName = "copernicus";
    nameservers = [ "1.1.1.1" ];
    interfaces.eno1 = {
      useDHCP = true;
      wakeOnLan = {
        enable = true;
        policy = [ "magic" ];
      };
      ipv4.addresses = [
        {
          address = "192.168.1.201";
          prefixLength = 24;
        }
      ];
    };
    firewall = {
      enable = true;
      interfaces = {
        eno1 = {
          allowedTCPPortRanges = [
            { from = 10000; to = 10100; } # temp stuff
          ];
          allowedUDPPorts = [ 59010 65530 ];
          allowedTCPPorts = [ 59010 2342 65530 12099 ];
        };
      };
    };
  };

  # don't touch these
  system.stateVersion = "24.05";
  home-manager.users.usr.home.stateVersion = "25.11";
}
