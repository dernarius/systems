{
  input_select = {
    kitchen_lights = {
      name = "Kitchen lights";
      options = [
        "Cabinets"
      ];
      initial = "Cabinets";
    };
    kitchen_onoff = {
      name = "Kitchen onoff";
      options = [
        "On"
        "Off"
      ];
      initial = "Off";
    };
  };
  scene = [
    {
      name = "Kitchen Off";
      entities = {
        "light.ikea_of_sweden_tradfri_driver_30w" = {
          state = "off";
        };
      };
    }
    {
      name = "Kitchen Cabinets";
      entities = {
        "light.ikea_of_sweden_tradfri_driver_30w" = {
          state = "on";
          brightness = 254;
        };
      };
    }
  ];
  automation =
    let
      remotes = [
        "59cfb9ffca183203abad3c7c005e86f0"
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
        alias = "Kitchen styrbar on";
        triggers = mkTriggers "turn_on";
        actions = [
          {
            action = "input_select.select_option";
            target.entity_id = "input_select.kitchen_onoff";
            data.option = "On";
          }
        ];
      }
      {
        alias = "Kitchen styrbar prev";
        triggers = mkTriggers "left";
        conditions = [
          {
            condition = "state";
            entity_id = "input_select.kitchen_onoff";
            state = [ "On" ];
          }
        ];
        actions = [
          {
            action = "input_select.select_previous";
            target.entity_id = "input_select.kitchen_lights";
          }
        ];
      }
      {
        alias = "Kitchen styrbar next";
        triggers = mkTriggers "right";
        conditions = [
          {
            condition = "state";
            entity_id = "input_select.kitchen_onoff";
            state = [ "On" ];
          }
        ];
        actions = [
          {
            action = "input_select.select_next";
            target.entity_id = "input_select.kitchen_lights";
          }
        ];
      }
      {
        alias = "Kitchen styrbar off";
        triggers = mkTriggers "turn_off";
        actions = [
          {
            action = "input_select.select_option";
            target.entity_id = "input_select.kitchen_onoff";
            data.option = "Off";
          }
        ];
      }
      {
        alias = "Kitchen lights set";
        triggers = [
          {
            trigger = "state";
            entity_id = [ "input_select.kitchen_onoff" ];
            to = [ "On" ];
          }
          {
            trigger = "state";
            entity_id = [ "input_select.kitchen_lights" ];
          }
        ];
        actions = [
          {
            service = "scene.turn_on";
            target.entity_id = "scene.kitchen_{{ states('input_select.kitchen_lights') | lower }}";
          }
        ];
      }
      {
        alias = "Kitchen lights off";
        triggers = [
          {
            trigger = "state";
            entity_id = [ "input_select.kitchen_onoff" ];
            to = [ "Off" ];
          }
        ];
        actions = [
          {
            service = "scene.turn_on";
            target.entity_id = "scene.kitchen_off";
          }
        ];
      }
    ];
}
