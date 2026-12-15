#!/usr/bin/env bash
# Collect everything needed to debug the IPU7 / IMX471 camera on the X1 Carbon Gen 14.
# Usage: bash scripts/camera-diag.sh   (asks for sudo once, for dmesg)
# Output: ~/camera-diag.txt

OUT="$HOME/camera-diag.txt"
TOOLS="nixpkgs#pciutils nixpkgs#usbutils nixpkgs#v4l-utils nixpkgs#libcamera nixpkgs#dmidecode"

run() {
  echo
  echo "===== $* ====="
  nix shell $TOOLS -c bash -c "$*" 2>&1
}

{
  run 'date; uname -r; cat /run/current-system/nixos-version'
  run 'sudo dmidecode -s system-product-name; sudo dmidecode -s system-version; sudo dmidecode -s bios-version'

  # 1. Is it a MIPI (IPU7) camera or a USB one?
  run 'lspci -nnk | grep -A3 -iE "multimedia|b05d"'
  run 'lsusb'

  # 2. What the firmware (ACPI) says is fitted. status 15 = present, 0 = absent.
  run 'for d in /sys/bus/acpi/devices/*; do h=$(cat $d/hid 2>/dev/null); case "$h" in TBE20A*|SONY471A|OVTI*|INT3472|INTC10*) echo "$(basename $d) hid=$h status=$(cat $d/status 2>/dev/null)";; esac; done'
  run 'ls -l /sys/bus/i2c/devices/ | grep -iE "TBE20|SONY|OVTI|INT3472"'

  # 3. Kernel side: modules, firmware, sensor probe.
  run 'lsmod | grep -iE "ipu|imx471|vd55g1|int3472|ipu_bridge|cvs|ivsc|v4l2loopback"'
  run 'for m in intel_ipu7 intel_ipu7_isys imx471 vd55g1 ipu_bridge intel_skl_int3472_discrete; do printf "%-30s " $m; modinfo -n $m 2>&1; done'
  run 'ls -l /run/current-system/firmware/lib/firmware/intel/ipu/ 2>&1; find -L /run/current-system/firmware -name "ipu7ptl_fw*" 2>/dev/null'
  run 'sudo dmesg | grep -iE "ipu7|ipu-bridge|imx471|TBE20A|int3472|vd55g1|cvs|firmware" | tail -n 80'

  # 4. Media graph and video nodes.
  run 'ls -l /dev/video* /dev/media* /dev/dma_heap/ /dev/udmabuf 2>&1'
  run 'for m in /dev/media*; do echo "--- $m"; media-ctl -d $m -p; done'
  run 'v4l2-ctl --list-devices'

  # 5. libcamera's view.
  run 'LIBCAMERA_LOG_LEVELS=*:INFO cam -l'

  # 6. PipeWire's view.
  run 'wpctl status | sed -n "/Video/,\$p"'
  run 'systemctl --user status wireplumber --no-pager | tail -n 20'
  run 'ls ~/.config/wireplumber/wireplumber.conf.d/ /etc/wireplumber/wireplumber.conf.d/ 2>&1'

  # 7. Leftovers from the Intel HAL attempt.
  run 'systemctl list-units --all "v4l2-relayd*" --no-pager'
  run 'journalctl -b -u "v4l2-relayd*" --no-pager | tail -n 40'

  # 8. Groups.
  run 'id'
} > "$OUT"

echo "Wrote $OUT"
