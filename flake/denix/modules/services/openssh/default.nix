{ delib, host, ... }: {
  denix.modules."services.openssh" = { cfg, myconfig, ... }: {
    options = with delib; {
      enable = boolOption true;
      port = portOption 42822;
    };

    nixos.ifEnabled =
      {
        pkgs,
        config,
        lib,
        ...
      }:
      let
        vpn = host.vpnAddress != null;

        mkRootScript =
          name: body:
          pkgs.writeShellScriptBin name ''
            set -euo pipefail
            if [ "$EUID" -ne 0 ]; then
              echo "Error: run this command as root." >&2
              exit 1
            fi
            ${body}
          '';
      in
      {
        services.openssh = {
          enable = true;
          openFirewall = false;
          startWhenNeeded = true;
          ports = [ ];
          listenAddresses = lib.optionals vpn [
            {
              addr = host.vpnAddress;
              inherit (cfg) port;
            }
          ];
          settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            PermitRootLogin = "no";
            AllowUsers = [ myconfig.user.name ];
            MaxAuthTries = 3;
            PerSourcePenalties = "crash:3600s authfail:3600s max:86400s";
          };
        };

        # TODO: move "tun0" to option
        networking.firewall.interfaces."tun0" = lib.mkIf vpn { allowedTCPPorts = [ cfg.port ]; };

        systemd.services."sshd-public@" = {
          description = "SSH per-connection Daemon";
          after = [
            "network.target"
            "sshd-keygen.service"
          ];
          wants = lib.mkIf config.services.openssh.generateHostKeys [ "sshd-keygen.service" ];
          stopIfChanged = false;
          path = [ config.programs.ssh.package ];
          environment.LD_LIBRARY_PATH = config.system.nssModules.path;

          serviceConfig = {
            ExecStart = lib.concatStringsSep " " [
              "-${lib.getExe' config.programs.ssh.package "sshd"}"
              "-i"
              "-D"
              "-f /etc/ssh/sshd_config"
            ];
            KillMode = "process";
            StandardInput = "socket";
            StandardError = "journal";
          };
        };

        systemd.sockets = {
          sshd = {
            enable = vpn;
            socketConfig.FreeBind = lib.mkIf vpn true;
          };

          sshd-public = {
            description = "Temporary public SSH socket";
            socketConfig = {
              ListenStream = [ "0.0.0.0:22" ];
              Accept = true;
              TriggerLimitIntervalSec = 0;
            };
          };
        };

        environment.systemPackages = [
          (mkRootScript "sshd-public-on" ''
            ${lib.getExe pkgs.nftables} add element inet nixos-fw temp-ports '{ tcp . 22 }' 2>/dev/null || true
            ${config.systemd.package}/bin/systemctl start sshd-public.socket
            echo "SSH temporarily available on 0.0.0.0:22"
          '')
          (mkRootScript "sshd-public-off" ''
            ${config.systemd.package}/bin/systemctl stop sshd-public.socket
            ${lib.getExe pkgs.nftables} delete element inet nixos-fw temp-ports '{ tcp . 22 }' 2>/dev/null || true
            echo "Public SSH listener stopped"
          '')
        ];
      };
  };
}
