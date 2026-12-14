# Home Assistant from nixpkgs-unstable. Each file in ./rooms adds its
# input_selects, scenes and automations (IKEA STYRBAR remotes cycling scenes).
# Integrations set up in the UI live in /var/lib/hass, not here.
{
  lib,
  pkgs,
  inputs,
  ...
}:

let
  unstable = inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  rooms = map import [
    ./rooms/bedroom.nix
    ./rooms/living-room.nix
    ./rooms/kitchen.nix
  ];
in
{
  services.home-assistant = {
    enable = true;
    package = unstable.home-assistant;
    extraComponents = [
      "default_config"
      "androidtv_remote"
      "google_translate"
      "homekit_controller"
      "met"
      "radio_browser"
      "tts"
      "zha"
    ];
    customComponents = [
      (pkgs.buildHomeAssistantComponent rec {
        owner = "cmos486";
        domain = "bravia_rest_api";
        version = "1.5.5";

        src = pkgs.fetchFromGitHub {
          owner = "cmos486";
          repo = "Bravia-REST-API";
          rev = "v${version}";
          hash = "sha256-hlXQNevDWIHoeud+IzzlADtJtcGm1kuAyONKmKQOka4=";
        };
      })
    ];
    openFirewall = true;
    config = {
      http.server_port = 8123;
      input_select = lib.mergeAttrsList (map (r: r.input_select) rooms);
      scene = lib.concatMap (r: r.scene) rooms;
      automation = lib.concatMap (r: r.automation) rooms;
    };
  };
}
