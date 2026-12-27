{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.updateGate;
  gate = lib.getExe cfg.package;
  notify = "${pkgs.libnotify}/bin/notify-send --app-name='Update gate' --icon=system-software-update";
  interval = toString (7 * 24 * 60 * 60);
  tokenRenewal = toString (330 * 24 * 60 * 60);
in
{
  options.custom.updateGate = {
    enable = lib.mkEnableOption "a weekly run of the update gate and its triage, at the first hour on mains power with a network connection, reported by a desktop notification";

    flake = lib.mkOption {
      type = lib.types.str;
      default = ".config/nixos";
      description = "Flake directory that the weekly run updates, relative to the home directory.";
    };

    keepRuns = lib.mkOption {
      type = lib.types.str;
      default = "90d";
      description = "Age after which systemd-tmpfiles removes the files of a run.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = pkgs.callPackage ../../tools/update-gate.nix {
        nix = config.nix.package;
        openssh = config.programs.ssh.package;
        systemd = config.systemd.package;
        supplyChain = config.custom.supplyChain.package;
        host = config.networking.hostName;
      };
      description = "The `update-gate` application, built against the Nix, OpenSSH and systemd of this system and its supply chain application.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user = {
      services.update-gate = {
        description = "Weekly update gate run and triage";
        unitConfig = {
          ConditionUser = "!@system";
          ConditionACPower = true;
        };
        serviceConfig = {
          Type = "oneshot";
          Nice = 19;
          IOSchedulingClass = "idle";
          WorkingDirectory = "%h/${cfg.flake}";
        };
        script = ''
          state="''${XDG_STATE_HOME:-$HOME/.local/state}/update-gate"
          stamp="$state/last-run"
          token="''${XDG_CONFIG_HOME:-$HOME/.config}/update-gate/claude-token.cred"
          if [ -e "$stamp" ] && [ $(($(date +%s) - $(stat -c %Y "$stamp"))) -lt ${interval} ]; then
            exit 0
          fi
          if ! ${config.networking.networkmanager.package}/bin/nm-online --quiet --timeout=10; then
            echo "no network connection, next check in an hour"
            exit 0
          fi

          run=$(${gate} "$PWD") || true
          if [ ! -e "$run/summary.json" ]; then
            ${notify} --urgency=critical "Update gate failed to run" "journalctl --user -u update-gate"
            exit 1
          fi
          failed=$(${pkgs.jq}/bin/jq -r '[.phases[] | select(.status == "failed") | .phase] | join(", ")' "$run/summary.json")
          if [ -n "$failed" ] && [ -s "$run/network.txt" ]; then
            echo "network errors in $run, next try in an hour"
            exit 0
          fi
          if [ -z "$failed" ] && [ ! -s "$run/inputs.tsv" ]; then
            echo "no input moved, next try in an hour"
            rm -r "$run"
            exit 0
          fi

          verdict="every phase passed"
          if [ -n "$failed" ]; then
            verdict="failed: $failed"
          fi
          if [ -e "$token" ] && [ $(($(date +%s) - $(stat -c %Y "$token"))) -gt ${tokenRenewal} ]; then
            verdict="$verdict; the Claude token is close to its expiry, renew it"
          fi
          triaged=true
          ${gate} triage "$run" || triaged=false
          touch "$stamp"
          if $triaged; then
            ${notify} "Update gate: $verdict" "Triage in $run/triage.md"
          else
            ${notify} --urgency=critical "Update gate: $verdict" "The triage failed: see $run/triage.log"
            exit 1
          fi
        '';
      };

      timers.update-gate = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "hourly";
          Persistent = true;
        };
      };

      tmpfiles.rules = [ "e %h/.local/state/update-gate - - - ${cfg.keepRuns}" ];
    };
  };
}
