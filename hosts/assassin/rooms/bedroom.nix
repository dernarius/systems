{
  input_select = {
    bedroom_lights = {
      name = "Bedroom lights";
      options = [
        "Ceiling"
        "White"
        "Mood"
      ];
      initial = "Mood";
    };
    bedroom_onoff = {
      name = "Bedroom onoff";
      options = [
        "On"
        "Off"
      ];
      initial = "On";
    };
  };
  scene = [
    {
      name = "Bedroom Off";
      entities = {
        "light.blas" = {
          state = "off";
        };
        "light.sham1" = {
          state = "off";
        };
        "light.sham2" = {
          state = "off";
        };
        "light.sham3" = {
          state = "off";
        };
        "light.bedroom" = {
          state = "off";
        };
      };
    }
    {
      name = "Bedroom Ceiling";
      entities = {
        "light.blas" = {
          state = "off";
        };
        "light.sham1" = {
          state = "off";
        };
        "light.sham2" = {
          state = "off";
        };
        "light.sham3" = {
          state = "off";
        };
        "light.bedroom" = {
          state = "on";
          brightness = 254;
        };
      };
    }
    {
      name = "Bedroom White";
      entities = {
        "light.blas" = {
          state = "on";
          brightness = 254;
          color_temp_kelvin = 2700;
        };
        "light.sham1" = {
          state = "on";
          brightness = 254;
          color_temp_kelvin = 2700;
        };
        "light.sham2" = {
          state = "on";
          brightness = 254;
          color_temp_kelvin = 2700;
        };
        "light.sham3" = {
          state = "on";
          brightness = 254;
          color_temp_kelvin = 2700;
        };
        "light.bedroom" = {
          state = "off";
        };
      };
    }
    {
      name = "Bedroom Mood";
      entities = {
        "light.blas" = {
          state = "on";
          brightness = 253;
          rgb_color = [
            255
            129
            253
          ];
        };
        "light.sham1" = {
          state = "on";
          brightness = 253;
          rgb_color = [
            0
            0
            255
          ];
        };
        "light.sham2" = {
          state = "on";
          brightness = 253;
          rgb_color = [
            255
            0
            0
          ];
        };
        "light.sham3" = {
          state = "on";
          brightness = 253;
          rgb_color = [
            255
            129
            253
          ];
        };
        "light.bedroom" = {
          state = "off";
        };
      };
    }
  ];
  automation =
    let
      remotes = [
        "02efedea0ccb8c91a18c0d3257093128"
        "41a8f163b4245c74a916c05cd1d59511"
      ];
      mkTrigger = remote_id: subtype: {
        trigger = "device";
        device_id = remote_id;
        domain = "zha";
        type = "remote_button_short_press";
        subtype = subtype;
      };
      mkTriggers = subtype: map (x: (mkTrigger x subtype)) remotes;
    in
    [
      {
        alias = "Bedroom styrbar on";
        triggers = mkTriggers "turn_on";
        actions = [
          {
            action = "input_select.select_option";
            target.entity_id = "input_select.bedroom_onoff";
            data.option = "On";
          }
        ];
      }
      {
        alias = "Bedroom styrbar prev";
        triggers = mkTriggers "left";
        conditions = [
          {
            condition = "state";
            entity_id = "input_select.bedroom_onoff";
            state = [ "On" ];
          }
        ];
        actions = [
          {
            action = "input_select.select_previous";
            target.entity_id = "input_select.bedroom_lights";
          }
        ];
      }
      {
        alias = "Bedroom styrbar next";
        triggers = mkTriggers "right";
        conditions = [
          {
            condition = "state";
            entity_id = "input_select.bedroom_onoff";
            state = [ "On" ];
          }
        ];
        actions = [
          {
            action = "input_select.select_next";
            target.entity_id = "input_select.bedroom_lights";
          }
        ];
      }
      {
        alias = "Bedroom styrbar off";
        triggers = mkTriggers "turn_off";
        actions = [
          {
            action = "input_select.select_option";
            target.entity_id = "input_select.bedroom_onoff";
            data.option = "Off";
          }
        ];
      }
      {
        alias = "Bedroom lights set";
        triggers = [
          {
            trigger = "state";
            entity_id = [ "input_select.bedroom_onoff" ];
            to = [ "On" ];
          }
          {
            trigger = "state";
            entity_id = [ "input_select.bedroom_lights" ];
          }
        ];
        actions = [
          {
            service = "scene.turn_on";
            target.entity_id = "scene.bedroom_{{ states('input_select.bedroom_lights') | lower }}";
          }
        ];
      }
      {
        alias = "Bedroom lights off";
        triggers = [
          {
            trigger = "state";
            entity_id = [ "input_select.bedroom_onoff" ];
            to = [ "Off" ];
          }
        ];
        actions = [
          {
            service = "scene.turn_on";
            target.entity_id = "scene.bedroom_off";
          }
        ];
      }
    ];
}
