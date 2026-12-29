# Session lock and pre-lock screensaver: a simple GTK password prompt, with
# swaylock as a fallback. Before locking, swayidle starts an unlocked
# fullscreen cmatrix screensaver; every lock path stops it first.

{
  config,
  pkgs,
  lib,
  variables,
  ...
}:

let
  v = import ../../theme/palette.nix { inherit config pkgs; };
  lockAck = pkgs.writeShellScript "gnesha-lock-ack" ''
    ${pkgs.coreutils}/bin/touch -- "$GNESHA_LOCK_ACK_FILE"
  '';
  # Unlocked animated screensaver shown between idleScreensaverSec and
  # idleLockSec. `start` backgrounds a fullscreen kitty running cmatrix and
  # records its pid/start-time in $XDG_RUNTIME_DIR; `stop` verifies that
  # identity before signalling the whole process group, and always succeeds
  # so it can never block locking. `run` is the in-terminal loop: restarting
  # cmatrix stops a stray keypress from dismissing the screensaver.
  screensaver = pkgs.writeShellApplication {
    name = "gnesha-screensaver";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.cmatrix
      pkgs.kitty
      pkgs.util-linux
    ];
    text = ''
      state_dir=""
      if [[ -n ''${XDG_RUNTIME_DIR:-} ]]; then
        state_dir="$XDG_RUNTIME_DIR/gnesha-screensaver"
      fi

      screensaver_identity() {
        local stat rest
        local -a fields
        [[ -r /proc/$1/stat ]] || return 1
        IFS= read -r stat < "/proc/$1/stat" || return 1
        rest=''${stat##*) }
        read -r -a fields <<< "$rest"
        [[ ''${fields[0]} != Z && ''${fields[0]} != X ]] || return 1
        printf '%s\n' "''${fields[19]}"
      }

      screensaver_existing() {
        local pid start current cmdline
        [[ -n $state_dir && -r $state_dir/state ]] || return 1
        read -r pid start < "$state_dir/state" || return 1
        [[ $pid =~ ^[0-9]+$ && $start =~ ^[0-9]+$ ]] || return 1
        current=$(screensaver_identity "$pid") || return 1
        [[ $current == "$start" ]] || return 1
        cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null) || return 1
        [[ $cmdline == *gnesha-screensaver* ]]
      }

      stop_screensaver() {
        local pid
        if [[ -z $state_dir ]]; then
          return 0
        fi
        if screensaver_existing; then
          read -r pid _ < "$state_dir/state" || true
          kill -TERM "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
          for _ in 1 2 3 4 5 6 7 8 9 10; do
            screensaver_identity "$pid" >/dev/null 2>&1 || break
            sleep 0.1
          done
          if screensaver_identity "$pid" >/dev/null 2>&1; then
            kill -KILL "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
          fi
        fi
        rm -f -- "$state_dir/state" 2>/dev/null || true
        return 0
      }

      start_screensaver() {
        local pid start
        if [[ -z $state_dir || -z ''${SWAYSOCK:-} ]]; then
          return 0
        fi
        mkdir -p -- "$state_dir" || return 0
        chmod 700 -- "$state_dir" || true
        if screensaver_existing; then
          return 0
        fi
        rm -f -- "$state_dir/state"
        setsid kitty --app-id=gnesha-screensaver --start-as=fullscreen \
          --override=enable_audio_bell=no \
          --override=visual_bell_duration=0 \
          -e "$0" run >/dev/null 2>&1 &
        pid=$!
        sleep 0.5
        start=$(screensaver_identity "$pid") || return 0
        printf '%s %s\n' "$pid" "$start" > "$state_dir/state" || true
        return 0
      }

      run_screensaver() {
        while true; do
          cmatrix -b -C green || true
          sleep 0.2
        done
      }

      case ''${1:-} in
        start) start_screensaver ;;
        stop) stop_screensaver ;;
        run) run_screensaver ;;
        *)
          printf 'usage: gnesha-screensaver [start|stop|run]\n' >&2
          exit 2
          ;;
      esac
    '';
  };
  lock = pkgs.writeShellApplication {
    name = "gnesha-lock";
    runtimeInputs = [
      pkgs.util-linux
      pkgs.coreutils
      pkgs.dbus
      pkgs.gtklock
      pkgs.swaylock
    ];
    text = ''
      ${screensaver}/bin/gnesha-screensaver stop || true
      # shellcheck disable=SC1091
      source ${../../cli/scripts/lock-readiness.sh}
      gnesha_lock_acquire
    '';
  };
  lockAndSuspend = pkgs.writeShellApplication {
    name = "gnesha-lock-and-suspend";
    runtimeInputs = [
      pkgs.util-linux
      pkgs.coreutils
      pkgs.dbus
      pkgs.gtklock
      pkgs.swaylock
      pkgs.acpi
      pkgs.systemd
    ];
    text = ''
      ${screensaver}/bin/gnesha-screensaver stop || true
      # shellcheck disable=SC1091
      source ${../../cli/scripts/lock-readiness.sh}
      gnesha_lock_and_suspend "$@"
    '';
  };
in
{
  home.packages = [
    lock
    lockAndSuspend
    screensaver
    pkgs.gtklock
  ];
  xdg.configFile."gtklock/config.ini".text = ''
    [main]
    gtk-theme=${config.gtk.theme.name}
    style=${config.xdg.configHome}/gtklock/style.css
    time-format=%H:%M
    date-format=%a, %d %b
    lock-command=${lockAck}
  '';
  xdg.configFile."gtklock/style.css".text = ''
    window {
      background-image: none;
      background-color: ${v.bg};
      color: ${v.foreground};
      font-family: monospace;
      font-size: ${toString variables.terminalFontSize}px;
    }
    #window-box {
      background-color: ${v.bg};
      border: 1px solid ${v.accent};
      border-radius: 0;
      padding: 28px;
    }
    entry { border-radius: 0; }
    button { border-radius: 0; }
  '';
  wayland.windowManager.sway.extraConfig = ''
    for_window [app_id="gnesha-screensaver"] fullscreen enable
    bindswitch --locked lid:on exec ${
      if variables.lidCloseSuspendOnBattery then
        "${lockAndSuspend}/bin/gnesha-lock-and-suspend --lid"
      else
        "${lock}/bin/gnesha-lock"
    }
  '';

  # Retain a known fallback during migration to the new locker.
  programs.swaylock = {
    enable = true;
    package = pkgs.swaylock;
    settings = {
      color = v.bg;
      "inside-color" = v.bg;
      "ring-color" = v.accentDark;
      "key-hl-color" = v.accent;
      "bs-hl-color" = v.critical;
      "line-color" = v.bg;
      "inside-clear-color" = v.bg;
      "ring-clear-color" = v.accent;
      "inside-ver-color" = v.bg;
      "ring-ver-color" = v.accent;
      "inside-wrong-color" = v.bg;
      "ring-wrong-color" = v.critical;
      "text-clear-color" = v.accent;
      "text-ver-color" = v.accent;
      "text-wrong-color" = v.critical;
    };
  };
}
