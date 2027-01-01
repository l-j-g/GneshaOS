# Sway compositor config — Manjaro-style bindings, themes, and startup.

{
  config,
  pkgs,
  lib,
  params,
  variables,
  ...
}:

let
  v = import ../../theme/palette.nix { inherit config pkgs; };
  mod = "Mod4";

  system = params.systemSettings;
  screenshotDir = lib.replaceStrings [ "~" ] [ config.home.homeDirectory ] variables.screenshotDir;
  mediaMountPoint = system.mediaMountPoint;
  mediaDirectories = {
    download = "${mediaMountPoint}/downloads";
    music = "${mediaMountPoint}/music";
    pictures = "${mediaMountPoint}/Pictures";
    videos = "${mediaMountPoint}/Videos";
  };

  # sway-extra.conf is static sway syntax, so user-adjustable values inside it
  # (gaps, screenshot upload URL) are filled in via placeholder substitution.
  extraConf =
    lib.replaceStrings
      [
        "__GAPS_INNER_PX__"
        "__GAPS_OUTER_PX__"
        "__STACKED_VIEW_FONT_SIZE__"
        "__SCREENSHOT_UPLOAD_URL__"
        "__ACCENT_COLOR__"
      ]
      [
        (toString variables.gapsInner + "px")
        (toString variables.gapsOuter + "px")
        (toString variables.stackedViewFontSize)
        variables.screenshotUploadUrl
        v.accent
      ]
      (builtins.readFile ./sway-extra.conf);

  # Terminal. Inlined (not $term var):
  # home-manager's sway module doesn't emit `set $term`/`set $menu` here.
  term = variables.terminal;
  # The default terminal shortcut attaches to one persistent tmux session.
  termCwd =
    if term == "ghostty" then
      "${term} --working-directory \"$(swaycwd 2>/dev/null || echo $HOME)\" -e tmux new-session -A -s main"
    else
      "${term} --directory \"$(swaycwd 2>/dev/null || echo $HOME)\" tmux new-session -A -s main";
  termFloat =
    if term == "ghostty" then "${term} --class floating_shell -e" else "${term} --class floating_shell";

  # Launcher (Manjaro: rofi combi = drun + run).
  rofiLauncher = "${config.home.homeDirectory}/.config/sway/scripts/gnesha-rofi";
  menu = "${rofiLauncher} -modes combi -show combi -combi-modes \"drun,run\" -terminal ${term} -show-icons -lines 10";

  # Clipboard picker (rofi + cliphist).
  clipboard = "cliphist list | ${rofiLauncher} -dmenu -p \"Select item to copy\" -lines 10 | cliphist decode | wl-copy";

  # Use an absolute path because Sway may be launched before Home Manager's
  # sessionPath is loaded into its environment.
  themePicker = "${config.home.homeDirectory}/.config/sway/scripts/theme-picker";
  scaleScript = "${config.home.homeDirectory}/.config/sway/scripts/scale.sh";
  settings = "${config.home.profileDirectory}/bin/gnesha-settings";

  # SwayOSD owns volume/brightness changes and displays the matching OSD.
  volumeUp = "swayosd-client --output-volume raise";
  volumeDown = "swayosd-client --output-volume lower";
  volumeMute = "swayosd-client --output-volume mute-toggle";
  micMute = "swayosd-client --input-volume mute-toggle";
  brightnessUp = "swayosd-client --brightness raise --device ${system.backlightDevice}";
  brightnessDown = "swayosd-client --brightness lower --device ${system.backlightDevice}";

  shortcutDefinitions = import ./keybindings.nix {
    inherit
      mod
      term
      termCwd
      termFloat
      menu
      clipboard
      volumeUp
      volumeDown
      volumeMute
      micMute
      brightnessUp
      brightnessDown
      themePicker
      scaleScript
      settings
      ;
  };
in
{
  gnesha.keybindings = shortcutDefinitions;

  xdg.userDirs = {
    enable = true;
    # The NixOS media-directory-setup service creates these after the drive
    # is mounted, avoiding accidental creation on the root filesystem.
    createDirectories = false;
    setSessionVariables = true;
    inherit (mediaDirectories)
      download
      music
      pictures
      videos
      ;
    extraConfig = {
      SCREENSHOTS = screenshotDir;
    };
  };

  # Keep the conventional paths usable while the directory contents live on
  # MooGoo. The links themselves live on the btrfs home volume; exFAT only
  # stores the target contents.
  home.file = {
    "Downloads".source = config.lib.file.mkOutOfStoreSymlink mediaDirectories.download;
    "Music".source = config.lib.file.mkOutOfStoreSymlink mediaDirectories.music;
    "Pictures".source = config.lib.file.mkOutOfStoreSymlink mediaDirectories.pictures;
    "Videos".source = config.lib.file.mkOutOfStoreSymlink mediaDirectories.videos;
  };

  wayland.windowManager.sway = {
    enable = true;
    # Keep Home Manager's default wrapper so greetd launches Sway with the
    # same Qt theme and plugin paths as a login shell. Otherwise Dolphin
    # falls back to a white palette despite the generated KDE colour files.
    extraSessionCommands = ''
      # The user profile is absent during the sandboxed Sway config check.
      if [ -r "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh" ]; then
        . "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh"
      fi
    '';
    systemd.enable = true;
    config = {
      modifier = mod;
      terminal = term;
      menu = menu;

      # Output scaling is owned by way-displays (see daemons.nix); Sway must not
      # also set it, or the two daemons overwrite each other on reconnect.
      # The Cyber Ganesha wallpaper is generated per output by the
      # cyberganesha-wallpaper user service (see daemons.nix).
      # Use Waybar below; do not also start Sway's default swaybar.
      bars = [ ];

      colors = {
        background = v.bg;
        focused = {
          border = v.accent;
          background = v.surface;
          text = v.foreground;
          indicator = v.accent;
          childBorder = v.surface;
        };
        focusedInactive = {
          border = v.subtleBg;
          background = v.surface;
          text = v.foreground;
          indicator = v.subtleBg;
          childBorder = v.subtleBg;
        };
        unfocused = {
          border = v.selection;
          background = v.surface;
          text = v.foreground;
          indicator = v.selection;
          childBorder = v.selection;
        };
        urgent = {
          border = v.critical;
          background = v.critical;
          text = v.bg;
          indicator = v.critical;
          childBorder = v.critical;
        };
        placeholder = {
          border = v.bg;
          background = v.bg;
          text = v.foreground;
          indicator = v.bg;
          childBorder = v.bg;
        };
      };

      input = {
        "type:touchpad" = {
          dwt = "enabled";
          tap = "enabled";
          natural_scroll = "enabled";
        };
        "type:keyboard" = {
          xkb_layout = system.keyboardLayout;
          xkb_options = system.keyboardOptions;
        };
      };

      startup = [
        { command = "xdg-user-dirs-update"; }
        { command = "wlsunset -l ${toString system.latitude} -L ${toString system.longitude}"; }
        { command = "dex -a -e SWAY"; }
        {
          command = "noisetorch -u && noisetorch -i";
          always = true;
        }
        {
          # Sway clears dynamic output backgrounds on config reload; reapply
          # the generated wallpaper whenever the config is reloaded.
          command = "${config.home.homeDirectory}/.config/sway/scripts/cyberganesha-wallpaper apply";
          always = true;
        }
      ];

      keybindings = lib.mapAttrs (_: binding: binding.command) config.gnesha.keybindings;
    };
    extraConfig = extraConf;
  };

}
