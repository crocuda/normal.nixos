{
  inputs,
  lib,
  normal,
  ...
}:
with lib; {
  flake-file.inputs = {
    yofi = {
      url = "github:l4l/yofi";
      # url = "github:crocuda/yofi";
      # url = "github:l4l/yofi?ref=09901e75cbdf2147553ab888adde480e57baa0d1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  ## Already imported
  # Must be imported once, otherwise options will be declared n times,
  # raising an error.
  # imports = [
  # inputs.mudras.flakeModules.default
  # ];

  normal.wm.niri = {
    includes = [
      normal.wm.base
      normal.wm.mudras
    ];
    nixos = {
      pkgs,
      user,
      ...
    }: {
      programs.niri.enable = true;

      # Niri systemd unit
      #
      # Deprecated in favor of home-manager
      systemd.user.services.niri = {
        enable = false;
        description = "A scrollable-tiling Wayland compositor";
        bindsTo = ["graphical-session.target"];
        after = [
          "graphical-session.target"
          "graphical-session-pre.target"
          "ssh-agent.service"
        ];
        wants = [
          "xdg-desktop-autostart.target"
          "graphical-session.target"
          "graphical-session-pre.target"
        ];
        before = [
          # "xdg-desktop-autostart.target"
          ## Error "graphical-session.target" not found:
          ## - when not using a session manager
          ## - or when logging through tty
          # "graphical-session.target"
        ];
        serviceConfig = {
          Type = "notify";
          Slice = "session.slice";
          ExecStart = "${pkgs.niri}/bin/niri --session";
        };
      };

      # Deprecated in favor of home-manager
      systemd.user.services.waybar = {
        enable = false;
        description = "";
        after = [
          "graphical-session-pre.target"
          "niri.services"
        ];
        wantedBy = ["niri.service"];
        wants = [
          # "xdg-desktop-autostart.target"
        ];
        before = [
          # "xdg-desktop-autostart.target"
        ];
        serviceConfig = {
          Slice = "app.slice";
          Type = "notify";
          ExecStart = [
            "${pkgs.waybar}/bin/waybar -c ~/.config/waybar/main.jsonc"
            "${pkgs.waybar}/bin/waybar -c ~/.config/waybar/metrics.jsonc"
            "${pkgs.waybar}/bin/waybar -c ~/.config/waybar/workspaces.jsonc"
          ];
        };
      };

      environment.systemPackages = with pkgs; [
        ## Window manager
        niri
        xwayland-satellite

        wl-clipboard

        ## Niri plugin
        # inputs.nirinit.packages.${system}.default

        ## Bars
        waybar

        ## Night light
        # redshift
        gammastep
      ];

      services.udev.packages = with pkgs; [
        via
      ];
      ## Restore niri session (desktop placement and window sizes).
      # services.nirinit = {
      # enable = true;
      # settings = {
      # };
      # };
    };
    homeManager = {
      lib,
      pkgs,
      config,
      ...
    }: {
      ## Remove gtk window buttons
      dconf = {
        enable = true;
        settings = {
          "org/gnome/desktop/wm/preferences" = {
            button-layout = "";
          };
        };
      };

      # Niri systemd unit
      #
      systemd.user.services.niri = {
        Unit = {
          Description = "A scrollable-tiling Wayland compositor";
          # bindsTo = ["graphical-session.target"];
          After = ["graphical-session-pre.target"];
          Wants = [
            "xdg-desktop-autostart.target"
            # "graphical-session-pre.target"
            "waybar_"
          ];
          Before = [
            "xdg-desktop-autostart.target"
            ## Error "graphical-session.target" not found:
            ## - when not using a session manager
            ## - or when logging through tty
            # "graphical-session.target"
          ];
        };
        Service = {
          Slice = "session.slice";
          Type = "notify";
          ExecStart = "${pkgs.niri}/bin/niri --session";
        };
      };

      # bars: main/metrics/workspaces
      systemd.user.services.waybar = {
        Install = {
          WantedBy = ["niri.service"];
        };
        Unit = {
          Description = "Run waybars";
          Requires = [
            "niri.service"
          ];
          After = [
            "niri.service"
            "graphical-session.target"
            "graphical-session-pre.target"
          ];
          Wants = [
            "graphical-session.target"
            "graphical-session-pre.target"
            "xdg-desktop-autostart.target"
          ];
          Before = [
            "xdg-desktop-autostart.target"
          ];
        };
        Service = {
          Slice = "session.slice";
          Type = "forking";
          ExecStart = let
            name = "waybar_script";
            text = ''
              set -e
              ${pkgs.waybar}/bin/waybar -c ~/.config/waybar/main.jsonc &
              ${pkgs.waybar}/bin/waybar -c ~/.config/waybar/metrics.jsonc &
              ${pkgs.waybar}/bin/waybar -c ~/.config/waybar/workspaces.jsonc &
            '';
            script = pkgs.writeShellScriptBin name text;
          in "${script}/bin/${name}";
        };
      };

      home.file = let
        screen = config.normal.wm.niri.screen;
      in
        {
          # App launcher
          ".config/yofi".source = dotfiles/yofi;

          ## Window Manager (niri)
          ".config/niri/config.kdl".source = dotfiles/niri/config.kdl;
          ".config/niri/outputs.kdl".source = dotfiles/niri/outputs.kdl;
          # submaps
          ".config/niri/main.kdl".source = dotfiles/niri/main.kdl;
          ".config/niri/manageable.kdl".source = dotfiles/niri/manageable-${screen}.kdl;

          # Notifications
          ".config/dunst/dunstrc".source = dotfiles/dunstrc;
        }
        // {
          # Bars
          ".config/waybar/main.jsonc".source = dotfiles/waybar/${screen}/main.jsonc;
          ".config/waybar/workspaces.jsonc".source = dotfiles/waybar/${screen}/workspaces.jsonc;
          ".config/waybar/metrics.jsonc".source = dotfiles/waybar/${screen}/metrics.jsonc;
          ".config/waybar/style.css".source = dotfiles/waybar/${screen}/style.css;
        };

      home.packages = with pkgs; let
        image_to_grayscale = pkgs.writeShellScriptBin "image_to_grayscale" ''
          convert $1 -colorspace gray $1.gray.jpeg
        '';
        # Yofi tests tend to fail under nixos maybe due to missing buildInputs,
        # so we disable them (TODO: We should PR the missing deps)
        yofi = inputs.yofi.packages.${system}.default.overrideAttrs {doCheck = false;};
      in [
        # Yofi and dependencies
        yofi

        # Wallpapers
        awww
        image_to_grayscale

        # notifications
        dunst
      ];
    };
  };
}
