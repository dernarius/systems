{
  input_select = {
    living_room_lights = {
      name = "Living room lights";
      options = [
        "Ceiling"
      ];
      initial = "Ceiling";
    };
    living_room_onoff = {
      name = "Living room onoff";
      options = [
        "On"
        "Off"
      ];
      initial = "Off";
    };
  };
  scene = [
    {
      name = "Living Room Off";
      entities = {
        "light.living_room" = {
          state = "off";
        };
      };
    }
    {
      name = "Living Room Ceiling";
      entities = {
        "light.living_room" = {
          state = "on";
          brightness = 254;
        };
      };
    }
  ];
  automation =
    let
      remotes = [
        "7463326b564f9c9bca9267f8f8f2ddc5"
        "9154dac5c58a39d5c997a77f16428386"
        "5b050c9673011587a5276583ddfb31d7"
        "6dc6c1450f2854326a6a7345305640a8"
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
        alias = "Living room styrbar on";
        triggers = mkTriggers "turn_on";
        actions = [
          {
            action = "input_select.select_option";
            target.entity_id = "input_select.living_room_onoff";
            data.option = "On";
          }
        ];
      }
      {
        alias = "Living room styrbar prev";
        triggers = mkTriggers "left";
        conditions = [
          {
            condition = "state";
            entity_id = "input_select.living_room_onoff";
            state = [ "On" ];
          }
        ];
        actions = [
          {
            action = "input_select.select_previous";
            target.entity_id = "input_select.living_room_lights";
          }
        ];
      }
      {
        alias = "Living room styrbar next";
        triggers = mkTriggers "right";
        conditions = [
          {
            condition = "state";
            entity_id = "input_select.living_room_onoff";
            state = [ "On" ];
          }
        ];
        actions = [
          {
            action = "input_select.select_next";
            target.entity_id = "input_select.living_room_lights";
          }
        ];
      }
      {
        alias = "Living room styrbar off";
        triggers = mkTriggers "turn_off";
        actions = [
          {
            action = "input_select.select_option";
            target.entity_id = "input_select.living_room_onoff";
            data.option = "Off";
          }
        ];
      }
      {
        alias = "Living room lights set";
        triggers = [
          {
            trigger = "state";
            entity_id = [ "input_select.living_room_onoff" ];
            to = [ "On" ];
          }
          {
            trigger = "state";
            entity_id = [ "input_select.living_room_lights" ];
          }
        ];
        actions = [
          {
            service = "scene.turn_on";
            target.entity_id = "scene.living_room_{{ states('input_select.living_room_lights') | lower }}";
          }
        ];
      }
      {
        alias = "Living room lights off";
        triggers = [
          {
            trigger = "state";
            entity_id = [ "input_select.living_room_onoff" ];
            to = [ "Off" ];
          }
        ];
        actions = [
          {
            service = "scene.turn_on";
            target.entity_id = "scene.living_room_off";
          }
        ];
      }
    ];
}
