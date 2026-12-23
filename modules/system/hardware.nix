{ pkgs, ... }:

let
  thinkpad-fan = pkgs.writeShellScriptBin "thinkpad-fan" ''
    set -e

    if [ "$(cat /sys/module/thinkpad_acpi/parameters/fan_control 2>/dev/null)" != "Y" ]; then
        ${pkgs.kmod}/bin/modprobe -r thinkpad_acpi 2>/dev/null && ${pkgs.kmod}/bin/modprobe thinkpad_acpi 2>/dev/null || true
    fi

    FAN_FILE="/proc/acpi/ibm/fan"

    if [ ! -f "$FAN_FILE" ]; then
        echo "Error: $FAN_FILE does not exist. Is thinkpad_acpi loaded with fan_control=1?" >&2
        exit 1
    fi

    show_status() {
        echo "=== ThinkPad Fan Status ==="
        local status speed level temp
        status=$(grep "^status:" "$FAN_FILE" | ${pkgs.gawk}/bin/awk '{print $2}')
        speed=$(grep "^speed:" "$FAN_FILE" | ${pkgs.gawk}/bin/awk '{print $2}')
        level=$(grep "^level:" "$FAN_FILE" | ${pkgs.gawk}/bin/awk '{print $2}')

        if [ "$level" = "disengaged" ] || [ "$level" = "full-speed" ]; then
            level="max"
        elif [ "$level" = "7" ]; then
            level="7 (max)"
        fi

        echo "status:		$status"
        echo "speed:		$speed RPM"
        echo "level:		$level"
        temp=$(${pkgs.gawk}/bin/awk '{print $2}' /proc/acpi/ibm/thermal 2>/dev/null || true)
        [ -n "$temp" ] && echo "cpu_temp:	''${temp}°C"
    }

    case "''${1:-}" in
        ""|status) show_status ;;
        auto)
            echo "level auto" > "$FAN_FILE"
            echo "Fan set to: auto (automatic hardware control)"
            ;;
        full|max)
            echo "level 7" > "$FAN_FILE"
            echo "Fan set to: max (level 7)"
            ;;
        disengaged)
            (echo "level full-speed" > "$FAN_FILE" 2>/dev/null) || (echo "level 7" > "$FAN_FILE")
            echo "Fan set to: max (full speed)"
            ;;
        [0-7])
            echo "level $1" > "$FAN_FILE"
            echo "Fan set to level: $1"
            ;;
        *)
            echo "Usage: fan [0-7 | auto | max | status]"
            echo "  fan auto    - Automatic hardware control (default)"
            echo "  fan max     - Maximum speed (level 7)"
            echo "  fan 1-7     - Specific speed level (1=lowest, 7=highest)"
            echo "  fan 0       - Turn fan off"
            echo "  fan status  - Show current fan speed, level, and temp"
            exit 1
            ;;
    esac
  '';

  fan = pkgs.writeShellScriptBin "fan" ''
    if [ "''${1:-}" = "" ] || [ "''${1:-}" = "status" ]; then
        exec ${thinkpad-fan}/bin/thinkpad-fan status
    else
        exec /run/wrappers/bin/sudo ${thinkpad-fan}/bin/thinkpad-fan "$@"
    fi
  '';
in
{
  # ThinkPad fan control
  boot.extraModprobeConfig = ''
    options thinkpad_acpi fan_control=1
  '';

  environment.systemPackages = [
    thinkpad-fan
    fan
  ];

  # ZRAM & VM tuning
  zramSwap = {
    enable = true;
    algorithm = "zstd";
  };

  boot.kernel.sysctl = {
    "vm.swappiness" = 180;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
    "vm.page-cluster" = 0;
  };

  # OOM killer
  services.earlyoom.enable = true;

  # Battery charge thresholds
  systemd.tmpfiles.rules = [
    "w /sys/class/power_supply/BAT0/charge_control_start_threshold - - - - 75"
    "w /sys/class/power_supply/BAT0/charge_control_end_threshold - - - - 80"
  ];

  # Graphics
  hardware.graphics = {
    enable = true;
    enable32Bit = pkgs.stdenv.hostPlatform.isx86_64;
  };

  # Bluetooth
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        PairableTimeout = 0;
      };
      Policy = {
        AutoEnable = true;
      };
    };
  };
  services.blueman.enable = true;

  # Re-enable Bluetooth after suspend (MediaTek MT7961 resets as hci1 on resume)
  systemd.services.bluetooth-resume = {
    description = "Power on Bluetooth adapter after suspend";
    after = [
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
      "bluetooth.service"
    ];
    wantedBy = [
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
    ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "bluetooth-resume" ''
        ${pkgs.util-linux}/bin/rfkill unblock bluetooth || true
        for _ in $(seq 1 20); do
          if ${pkgs.bluez}/bin/bluetoothctl show >/dev/null 2>&1; then
            ${pkgs.bluez}/bin/bluetoothctl power on >/dev/null 2>&1 || true
            exit 0
          fi
          sleep 0.5
        done
      '';
    };
  };

  # Power, firmware & storage
  services.power-profiles-daemon.enable = true;
  services.upower.enable = true;
  services.fwupd.enable = true;
  services.udisks2.enable = true;
  services.gvfs.enable = true;
  services.tumbler.enable = true;
}
