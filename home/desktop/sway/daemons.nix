# Session daemons — the Manjaro-style systemd user services plus idle/config
# managers. All are tied to the sway session target.

{
  pkgs,
  lib,
  params,
  variables,
  config,
  ...
}:

let
  sessionTarget = "sway-session.target";
  system = params.systemSettings;
in
{
  # --- Idle: screensaver -> dim -> lock -> DPMS off -> suspend on battery.
  # Timeouts and dim level come from home/variables.nix. The screensaver is
  # unlocked; gnesha-lock (and gnesha-lock-and-suspend) stop it before locking,
  # and its resumeCommand stops it when input returns.
  services.swayidle = {
    enable = true;
    timeouts = [
      {
        timeout = variables.idleScreensaverSec;
        command = "${config.home.profileDirectory}/bin/gnesha-screensaver start";
        resumeCommand = "${config.home.profileDirectory}/bin/gnesha-screensaver stop";
      }
      {
        timeout = variables.idleDimSec;
        command = "${pkgs.brightnessctl}/bin/brightnessctl -s && ${pkgs.brightnessctl}/bin/brightnessctl set ${toString variables.idleDimPercent}";
        resumeCommand = "${pkgs.brightnessctl}/bin/brightnessctl -r";
      }
      {
        timeout = variables.idleLockSec;
        command = "${config.home.profileDirectory}/bin/gnesha-lock";
      }
      {
        timeout = variables.idleOffSec;
        command = "${pkgs.sway}/bin/swaymsg \"output * power off\"";
        resumeCommand = "${pkgs.sway}/bin/swaymsg \"output * power on\"";
      }
    ]
    ++ lib.optionals (variables.idleSuspendSec != null) [
      {
        timeout = variables.idleSuspendSec;
        command = "${config.home.profileDirectory}/bin/gnesha-lock-and-suspend";
      }
    ];
    # attrset form (list form is deprecated in home-manager). The initial
    # login screen is provided by greetd/tuigreet; this service only handles
    # idle and sleep locking inside an already-running Sway session.
    events = {
      before-sleep = "${config.home.profileDirectory}/bin/gnesha-lock";
      lock = "${config.home.profileDirectory}/bin/gnesha-lock";
      after-resume = "${pkgs.sway}/bin/swaymsg 'output * power on'";
      unlock = "${pkgs.sway}/bin/swaymsg 'output * power on'";
    };
    systemdTargets = [ sessionTarget ];
  };

  # Monitor configuration daemon. It owns output scaling, because direct Sway
  # changes are reverted on the next reconnect, so the per-monitor list below is
  # the only scale authority. The internal panel follows the shared preference;
  # the external monitor keeps a machine-specific scale from
  # system-parameters.nix.
  services.way-displays = {
    enable = true;
    systemdTarget = sessionTarget;
    settings = {
      # Use explicit scales instead of DPI-based auto-scaling.
      AUTO_SCALE = false;
      # The scale shortcut reports the factor without a verbose display toast.
      CALLBACK_CMD = "";

      SCALE = [
        {
          NAME_DESC = system.monitors.internal;
          SCALE = builtins.fromJSON (toString variables.displayScale);
        }
        {
          NAME_DESC = system.monitors.external;
          SCALE = system.monitors.externalScale;
        }
      ];
    };
  };

  # --- Generate and apply the Cyber Ganesha wallpaper for every output.
  # The service renders at each output's current pixel size and regenerates
  # when Sway emits output geometry or hotplug events.
  systemd.user.services.cyberganesha-wallpaper = {
    Unit = {
      Description = "Cyber Ganesha wallpaper generator";
      PartOf = [ sessionTarget ];
      After = [ sessionTarget ];
    };
    Service = {
      ExecStart = "${config.home.homeDirectory}/.config/sway/scripts/cyberganesha-wallpaper watch";
      # Change the unit text when the generator changes so sd-switch restarts
      # the watcher after rebuilds instead of leaving the old script running.
      Environment = "CYBERGANESHA_WALLPAPER_REVISION=${builtins.hashFile "sha256" ./scripts/cyberganesha-wallpaper}";
      Restart = "always";
      RestartSec = 2;
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # swayr — alt-tab style window switching.
  programs.swayr = {
    enable = true;
    systemd = {
      enable = true;
      target = sessionTarget;
    };
  };

  # Clipboard history (store + watch).
  services.cliphist = {
    enable = true;
    allowImages = true;
    systemdTargets = [ sessionTarget ];
  };

  # --- Focus flash animation.
  systemd.user.services.flashfocus = {
    Unit = {
      Description = "Flashfocus window focus animation";
      PartOf = [ sessionTarget ];
      After = [ sessionTarget ];
    };
    Service = {
      ExecStart = "${pkgs.flashfocus}/bin/flashfocus";
      Restart = "on-failure";
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # --- Keep clipboard contents after the owning app closes.
  systemd.user.services.wl-clip-persist = {
    Unit = {
      Description = "wl-clip-persist clipboard persistence";
      PartOf = [ sessionTarget ];
      After = [ "sway-session-pre.target" ];
    };
    Service = {
      ExecStart = "${pkgs.wl-clip-persist}/bin/wl-clip-persist --clipboard regular --all-mime-type-regex '(?i)^(?!image/x-inkscape-svg).+'";
      Restart = "on-failure";
      RestartSec = 1;
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # --- Calendar reminders daemon.
  systemd.user.services.calcurse-daemon = {
    Unit = {
      Description = "Calcurse calendar daemon";
      PartOf = [ sessionTarget ];
      StartLimitBurst = 5;
      StartLimitIntervalSec = 30;
    };
    Service = {
      Type = "forking";
      ExecCondition = "${config.home.homeDirectory}/.config/sway/scripts/calcurse-daemon-enabled %h/.calcurse/conf";
      ExecStart = "${pkgs.calcurse}/bin/calcurse --daemon";
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # --- Keep playerctld alive so `playerctl` media keys stay responsive.
  systemd.user.services.playerctld = {
    Unit = {
      Description = "Playerctl media player daemon";
      PartOf = [ sessionTarget ];
    };
    Service = {
      ExecStart = "${pkgs.playerctl}/bin/playerctld daemon";
      Restart = "on-failure";
      RestartSec = 1;
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # --- PolicyKit authentication agent (auth prompts for mounts, etc).
  systemd.user.services.polkit-gnome = {
    Unit = {
      Description = "Polkit GNOME authentication agent";
      PartOf = [ sessionTarget ];
      After = [ "sway-session-pre.target" ];
    };
    Service = {
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # --- Optional auto split orientation.
  # sway-autotile only reacts to newly mapped windows, so a split chosen with
  # Mod1+j / Mod1+k is not revisited when focus moves.
  systemd.user.services.autotiling = lib.mkIf variables.autotilingEnabled {
    Unit = {
      Description = "Autotiling for Sway";
      PartOf = [ sessionTarget ];
      After = [ sessionTarget ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${config.home.homeDirectory}/.config/sway/scripts/sway-autotile";
      Restart = "on-failure";
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # --- Power status notifications (AC/battery transitions).
  systemd.user.services.poweralertd = {
    Unit = {
      Description = "Power status notifications";
      After = [ sessionTarget ];
      PartOf = [ sessionTarget ];
    };
    Service = {
      ExecStart = "${pkgs.poweralertd}/bin/poweralertd";
      Restart = "on-failure";
    };
    Install.WantedBy = [ sessionTarget ];
  };

  # --- Adaptive ambient brightness. Wluma learns manual adjustments and
  # interpolates the preferred brightness for each ambient-light level.
  services.wluma = lib.mkIf variables.autoBrightness {
    enable = true;
    systemd = {
      enable = true;
      target = sessionTarget;
    };
    settings = {
      als.iio = {
        path = builtins.dirOf system.alsSensorPath;
        thresholds = {
          "0" = "night";
          "20" = "dark";
          "80" = "dim";
          "250" = "normal";
          "500" = "bright";
          "800" = "outdoors";
        };
      };
      output.backlight = [
        {
          name = system.monitors.internal;
          path = "/sys/class/backlight/${system.backlightDevice}";
          # Learn from ambient light only; avoid screen-content-driven changes.
          capturer = "none";
        }
      ];
    };
  };
}
