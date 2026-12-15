{ ... }:

{
  # ThinkPad ACPI fan control
  boot.extraModprobeConfig = ''
    options thinkpad_acpi fan_control=1
  '';

  # ZRAM Swap & VM tuning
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

  # Prevent hard freezes under memory pressure
  services.earlyoom.enable = true;

  # ThinkPad battery charge thresholds (75% start / 80% stop)
  systemd.tmpfiles.rules = [
    "w /sys/class/power_supply/BAT0/charge_control_start_threshold - - - - 75"
    "w /sys/class/power_supply/BAT0/charge_control_end_threshold - - - - 80"
  ];

  # AMD Radeon Vega graphics
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  # Bluetooth (powered off at boot, toggled via Waybar)
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
    settings = {
      Policy = {
        AutoEnable = false;
      };
    };
  };
  services.blueman.enable = true;

  # Power, firmware (LVFS for ThinkPad), and removable storage
  services.power-profiles-daemon.enable = true;
  services.upower.enable = true;
  services.fwupd.enable = true;
  services.udisks2.enable = true;
  services.gvfs.enable = true;
  services.tumbler.enable = true;
}
