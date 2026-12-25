# Boots the module and checks the server answers, finds an ffmpeg that
# encodes H.264 and HEVC, and advertises itself over Avahi.
{ pkgs, module }:

pkgs.testers.runNixOSTest {
  name = "rabbit-ears";

  nodes.machine = {
    imports = [ module ];
    services.rabbit-ears = {
      enable = true;
      openFirewall = true;
      avahi = true;
      mediaDirs = [ "/home/media" ];
    };
    systemd.tmpfiles.rules = [
      "d /home/media 0755 root root -"
      "f /home/media/clip.mkv 0644 root root -"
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
      machine.wait_for_open_port(8477)

      health = json.loads(machine.succeed("curl --fail --silent http://127.0.0.1:8477/api/v2/health"))
      assert health["status"] == "ok", health
      assert health["version"] == "${nodes.machine.services.rabbit-ears.package.version}", health
      assert health["setupRequired"], health

      with subtest("the server's PATH has the tools it runs"):
          pid = machine.succeed("systemctl show --property MainPID --value rabbit-ears").strip()
          path = machine.succeed(f"tr '\\0' '\\n' < /proc/{pid}/environ | sed -n 's/^PATH=//p'").strip()
          for tool in ["ffmpeg", "ffprobe", "nice", "pkill", "avahi-publish-service"]:
              machine.succeed(f"PATH={path} type -P {tool}")
          encoders = machine.succeed(f"PATH={path} ffmpeg -hide_banner -encoders")
          for encoder in ["libx264", "libx265"]:
              assert encoder in encoders, f"ffmpeg lacks {encoder}"

      with subtest("the sandbox shows the media folders read-only and hides the rest of /home"):
          sandbox = f"nsenter --target {pid} --mount"
          machine.succeed(f"{sandbox} test -e /home/media/clip.mkv")
          machine.fail(f"{sandbox} touch /home/media/new")
          machine.fail(f"{sandbox} test -e /home/other")
          machine.succeed("test -s /var/lib/rabbit-ears/rabbit-ears.db")

      with subtest("the server advertises itself over Avahi"):
          machine.wait_until_succeeds("avahi-browse --terminate --parsable _rabbit-ears._tcp | grep -q Rabbit", timeout=60)
    '';
}
