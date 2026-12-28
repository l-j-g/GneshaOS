{
  variables,
  pkgs,
  ...
}:

{
  home.packages = if variables.blueBubblesEnable then [ pkgs.bluebubbles ] else [ ];
}
