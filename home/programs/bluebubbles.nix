{
  variables,
  pkgs,
  ...
}:

let
  # Upstream sk3llo/ffmpeg_kit_flutter re-uploaded the 8.1.2-min tarball after
  # the pinned nixpkgs snapshot; override the stale hash until nixpkgs catches up.
  ffmpegKit = pkgs.fetchzip {
    name = "ffmpeg-kit-linux-x86_64-min-8.1.2";
    url = "https://github.com/sk3llo/ffmpeg_kit_flutter/releases/download/8.1.2-min/ffmpeg-kit-linux-x86_64-min-8.1.2.tar.gz";
    hash = "sha256-O5hDf12HfUzKxemp1IIuWTYd48rdPYEIIbUSP0gVRcU=";
    stripRoot = false;
  };

  bluebubbles = pkgs.bluebubbles.overrideAttrs (
    old:
    pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isx86_64 {
      env = (old.env or { }) // {
        FFMPEGKIT_LOCAL_DIR = "${ffmpegKit}/ffmpeg-kit";
      };
    }
  );
in
{
  home.packages = if variables.blueBubblesEnable then [ bluebubbles ] else [ ];
}
