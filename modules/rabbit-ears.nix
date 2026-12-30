{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.rabbit-ears;
  defaultDataDir = "/var/lib/rabbit-ears";
  privilegedPort = cfg.port < 1024;
  inherit (lib)
    mkEnableOption
    mkIf
    mkMerge
    mkOption
    mkPackageOption
    types
    ;
in
{
  options.services.rabbit-ears = {
    enable = mkEnableOption "the Rabbit Ears media server";

    package = mkPackageOption pkgs "rabbit-ears" { };

    port = mkOption {
      type = types.port;
      default = 8477;
      description = "TCP port for HTTP and HTTPS, and UDP port for LAN discovery.";
    };

    openFirewall = mkOption {
      type = types.bool;
      default = false;
      description = "Open {option}`port` over TCP and UDP in the firewall.";
    };

    dataDir = mkOption {
      type = types.str;
      default = defaultDataDir;
      description = "The database, metadata cache, images, thumbnails and transcode cache.";
    };

    user = mkOption {
      type = types.str;
      default = "rabbit-ears";
      description = "User the server runs as; created when left at the default.";
    };

    group = mkOption {
      type = types.str;
      default = "rabbit-ears";
      description = "Group the server runs as; created when left at the default.";
    };

    mediaDirs = mkOption {
      type = types.listOf types.path;
      default = [ ];
      example = [ "/srv/media" ];
      description = ''
        Library folders, made visible read-only to the server's sandbox, which
        otherwise hides home directories. The user or group must still be
        able to read them.
      '';
    };

    environment = mkOption {
      type = types.attrsOf types.str;
      default = { };
      example = {
        RABBIT_EARS_URL = "https://media.example.com";
      };
      description = "Extra environment variables for the server.";
    };

    environmentFile = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = "/run/secrets/rabbit-ears.env";
      description = "File of extra environment variables, such as RABBIT_EARS_TMDB_KEY, kept out of the store.";
    };

    avahi = mkOption {
      type = types.bool;
      default = false;
      description = "Run avahi-daemon with service publishing, so clients find the server over Bonjour.";
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      systemd.services.rabbit-ears = {
        description = "Rabbit Ears media server";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ] ++ lib.optional cfg.avahi "avahi-daemon.service";
        unitConfig.RequiresMountsFor = [ cfg.dataDir ] ++ cfg.mediaDirs;

        # The options' variables win: the firewall and the state directory
        # follow them.
        environment = cfg.environment // {
          RABBIT_EARS_PORT = toString cfg.port;
          RABBIT_EARS_DB = "${cfg.dataDir}/rabbit-ears.db";
          RABBIT_EARS_DATA = cfg.dataDir;
        };

        serviceConfig = {
          ExecStart = lib.getExe cfg.package;
          User = cfg.user;
          Group = cfg.group;
          EnvironmentFile = lib.optional (cfg.environmentFile != null) cfg.environmentFile;
          Restart = "on-failure";
          RestartSec = 5;
          UMask = "0027";

          StateDirectory = mkIf (cfg.dataDir == defaultDataDir) "rabbit-ears";
          StateDirectoryMode = "0750";
          # A bind mount, unlike ReadWritePaths, also reaches a folder under
          # the hidden /home.
          BindPaths = mkIf (cfg.dataDir != defaultDataDir) [ cfg.dataDir ];
          BindReadOnlyPaths = cfg.mediaDirs;

          # A port below 1024 needs CAP_NET_BIND_SERVICE in the host's user
          # namespace, which PrivateUsers would withhold.
          AmbientCapabilities = lib.optional privilegedPort "CAP_NET_BIND_SERVICE";
          CapabilityBoundingSet = if privilegedPort then "CAP_NET_BIND_SERVICE" else "";
          LockPersonality = true;
          MemoryDenyWriteExecute = true;
          NoNewPrivileges = true;
          PrivateDevices = true;
          PrivateTmp = true;
          PrivateUsers = !privilegedPort;
          ProtectClock = true;
          ProtectControlGroups = true;
          ProtectHome = "tmpfs";
          ProtectHostname = true;
          ProtectKernelLogs = true;
          ProtectKernelModules = true;
          ProtectKernelTunables = true;
          ProtectProc = "invisible";
          ProtectSystem = "strict";
          # Netlink lists the interfaces that decide which addresses are on
          # the LAN.
          RestrictAddressFamilies = [
            "AF_UNIX"
            "AF_INET"
            "AF_INET6"
            "AF_NETLINK"
          ];
          RestrictNamespaces = true;
          RestrictRealtime = true;
          RestrictSUIDSGID = true;
          SystemCallArchitectures = "native";
          SystemCallFilter = [
            "@system-service"
            "~@privileged"
          ];
        };
      };

      systemd.tmpfiles.settings.rabbit-ears = mkIf (cfg.dataDir != defaultDataDir) {
        ${cfg.dataDir}.d = {
          inherit (cfg) user group;
          mode = "0750";
        };
      };

      users.users = mkIf (cfg.user == "rabbit-ears") {
        rabbit-ears = {
          isSystemUser = true;
          inherit (cfg) group;
          home = cfg.dataDir;
        };
      };

      users.groups = mkIf (cfg.group == "rabbit-ears") { rabbit-ears = { }; };

      networking.firewall = mkIf cfg.openFirewall {
        allowedTCPPorts = [ cfg.port ];
        allowedUDPPorts = [ cfg.port ];
      };
    }

    (mkIf cfg.avahi {
      services.avahi = {
        enable = true;
        settings.publish = {
          disable-publishing = false;
          disable-user-service-publishing = false;
          publish-addresses = true;
        };
      };
    })
  ]);
}
