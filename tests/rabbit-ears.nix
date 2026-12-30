# Boots the module with package and checks the server answers with the web
# client embedded, finds an ffmpeg that encodes H.264 and HEVC, scans a
# library under its sandbox, and advertises itself over Avahi.
{
  pkgs,
  module,
  package,
  dataDir ? "/var/lib/rabbit-ears",
  port ? 8477,
}:

let
  inherit (pkgs) lib;
  # A unit's sandbox as systemd-run properties, to run a command as the
  # server would.
  sandbox =
    serviceConfig:
    let
      value = v: if lib.isBool v then lib.boolToString v else toString v;
      settings = removeAttrs serviceConfig [
        "ExecStart"
        "Restart"
        "RestartSec"
        "EnvironmentFile"
        "StateDirectory"
        "StateDirectoryMode"
      ];
    in
    lib.concatStringsSep " " (
      lib.concatLists (
        lib.mapAttrsToList (
          name: v: map (x: "--property ${lib.escapeShellArg "${name}=${value x}"}") (lib.toList v)
        ) settings
      )
    );
  clip = pkgs.runCommand "clip.mp4" { nativeBuildInputs = [ pkgs.ffmpeg ]; } ''
    ffmpeg -v error -f lavfi -i testsrc=duration=5:size=320x240:rate=25 \
      -f lavfi -i sine=duration=5 -c:v libx264 -c:a aac -shortest $out
  '';
in
pkgs.testers.runNixOSTest {
  name = package.pname;

  nodes.machine = {
    imports = [ module ];
    services.rabbit-ears = {
      enable = true;
      inherit package dataDir port;
      openFirewall = true;
      avahi = true;
      mediaDirs = [ "/home/media" ];
    };
    systemd.tmpfiles.rules = [
      "d /home/media/Movies 0755 root root -"
      "f /home/other 0644 root root -"
    ];
    environment.systemPackages = [ pkgs.curl ];
    virtualisation.memorySize = 2048;
  };

  testScript =
    { nodes, ... }:
    ''
      import json

      machine.wait_for_unit("rabbit-ears.service")
      machine.wait_for_open_port(${toString port})

      health = json.loads(machine.succeed("curl --fail --silent http://127.0.0.1:${toString port}/api/v2/health"))
      assert health["status"] == "ok", health
      assert health["version"] == "${nodes.machine.services.rabbit-ears.package.version}", health
      assert health["setupRequired"], health

      with subtest("the server serves the web client and its credits"):
          assert "<title>Rabbit Ears</title>" in machine.succeed("curl --fail --silent http://127.0.0.1:${toString port}/")
          credits = json.loads(machine.succeed("curl --fail --silent http://127.0.0.1:${toString port}/admin/open-source.json"))
          names = {c["name"] for c in credits}
          for name in ["Go", "Lucide", "react"]:
              assert name in names, f"credits lack {name}"

      with subtest("the server's PATH has the tools it runs"):
          pid = machine.succeed("systemctl show --property MainPID --value rabbit-ears").strip()
          path = machine.succeed(f"tr '\\0' '\\n' < /proc/{pid}/environ | sed -n 's/^PATH=//p'").strip()
          for tool in ["ffmpeg", "ffprobe", "nice", "pkill", "avahi-publish-service"]:
              machine.succeed(f"PATH={path} type -P {tool}")
          encoders = machine.succeed(f"PATH={path} ffmpeg -hide_banner -encoders")
          for encoder in ["libx264", "libx265"]:
              assert encoder in encoders, f"ffmpeg lacks {encoder}"

      with subtest("ffmpeg encodes H.264 and HEVC under the service's sandbox"):
          nice = machine.succeed(f"PATH={path} type -P nice").strip()
          for encoder in ["libx264", "libx265"]:
              machine.succeed(
                  f"systemd-run --wait --pipe --collect ${sandbox nodes.machine.systemd.services.rabbit-ears.serviceConfig} --property Environment=PATH={path} "
                  f"{nice} -n 19 ffmpeg -v error -f lavfi -i testsrc=duration=1:size=320x240 -c:v {encoder} -f null -"
              )

      with subtest("the sandbox shows the media folders read-only and hides the rest of /home"):
          ns = f"nsenter --target {pid} --mount"
          machine.succeed(f"{ns} test -d /home/media/Movies")
          machine.fail(f"{ns} touch /home/media/new")
          machine.fail(f"{ns} test -e /home/other")
          machine.succeed("test -s ${dataDir}/rabbit-ears.db")

      with subtest("a scan probes a movie with ffprobe"):
          import shlex

          def call(method, path, body=None, token=None):
              args = f"--fail --silent --show-error --request {method} http://127.0.0.1:${toString port}/api/v2{path}"
              if token:
                  args += f" --header 'Authorization: Bearer {token}'"
              if body is not None:
                  args += " --header 'Content-Type: application/json' --data " + shlex.quote(json.dumps(body))
              out = machine.succeed(f"curl {args}")
              return json.loads(out) if out.strip() else None

          machine.succeed("mkdir -p '/home/media/Movies/Clip (2020)'")
          machine.succeed("cp ${clip} '/home/media/Movies/Clip (2020)/Clip (2020).mp4'")
          machine.succeed("chmod -R a+rX /home/media")
          token = call("POST", "/setup", {
              "serverName": "Test", "name": "Admin", "email": "admin@example.com",
              "password": "correct horse", "deviceName": "test", "platform": "web",
          })["token"]
          library = call("POST", "/libraries", {"name": "Movies", "kind": "movies"}, token)
          call("POST", f"/libraries/{library['id']}/folders", {"path": "/home/media/Movies"}, token)

          def probed(_):
              items = call("GET", "/items?kind=movie", token=token)["items"]
              if len(items) != 1:
                  return False
              files = call("GET", f"/media-files?itemId={items[0]['id']}", token=token)["items"]
              return len(files) == 1 and len(files[0]["tracks"]) == 2

          # A new library's scan task is due at once.
          retry(probed, timeout_seconds=180)

      with subtest("the server advertises itself over Avahi"):
          machine.wait_until_succeeds("avahi-browse --terminate --parsable _rabbit-ears._tcp | grep -q ';_rabbit-ears._tcp;'", timeout=60)
    '';
}
