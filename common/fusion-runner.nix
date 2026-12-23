# This machine as a Fusion runner: Fusion on theseus hands it work over ssh (user fusion-runner, forced command),
# avoiding it while you're at the keyboard. Imported by kant and copernicus.
#
# Claude Code as a worker (harness `claude-code`, billed to the Claude subscription, not the ledger): log in once
# per machine as the runner user:
#   sudo -u fusion-runner -i claude
{ config, lib, pkgs, inputs, ... }:
let
  # Fusion's public key (`sudo fusion-ctl runners pubkey` on theseus); it may only run the forced command
  fusionKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIN0KiuJUWiZO1wT9PfVhpVL3ekjqTSehJtJrazxkVno2 fusion@theseus";
in {
  imports = [ inputs.fusion.nixosModules.runner ];

  services.fusion-runner = {
    enable = true;
    authorizedKeys = lib.optional (fusionKey != null) fusionKey;
    settings = {
      memory_max = "8G";      # per run, unless the run asks for less
      cpu_weight = 50;        # below your own processes (default 100)
    };
    # i3: logind can't tell when you're idle without this (X11 idle time -> logind IdleHint)
    x11IdleHint.enable = true;
  };

  # start the idle hint with the X session (i3 doesn't start graphical-session.target by itself)
  services.xserver.displayManager.sessionCommands = ''
    ${pkgs.systemd}/bin/systemctl --user import-environment DISPLAY XAUTHORITY
    ${pkgs.systemd}/bin/systemctl --user start fusion-x11-idlehint.service
  '';

  # runs get the login PATH of fusion-runner, so `claude` must be system-wide (home-manager only gives it to usr)
  environment.systemPackages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code ];
}
