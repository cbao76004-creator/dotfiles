#!/usr/bin/env bash
# Nạp EDID AG2717QS1 vào hệ live ĐANG chạy (không reboot, mất khi tắt máy).
# Dùng: curl -fL URL | sudo bash
set -euo pipefail
die() { echo "LỖI: $*" >&2; exit 1; }
main() {
  [[ $EUID -eq 0 ]] || die "cần quyền root: ... | sudo bash"
  local param=/sys/module/drm/parameters/edid_firmware fw=/run/edid-live val="" s c
  local dp=()
  [[ -e $param ]] || die "kernel live không bật CONFIG_DRM_LOAD_EDID_FIRMWARE"
  for s in /sys/class/drm/card*-DP-*/status; do
    [[ -e $s ]] || die "không có cổng DP nào: driver GPU chưa chạy (xem: lspci -k | grep -A3 VGA)"
    [[ $(<"$s") == connected ]] && dp+=("$s")
  done
  (( ${#dp[@]} )) || die "không cổng DP nào báo connected"

  mkdir -p $fw/edid
  base64 -d > $fw/edid/monitor_2k.bin <<'B64'
AP///////wA17gAnAAAAABYkAQS1OyF4O4IFrU9KpiYNUFSnywCBwIGAlQCpwLMA0cABAQEBs7wA
oKCgKFAwIDUAVVAhAAAaAAAA/wAwMDAwMDAwMDAwMDAxAAAA/QBMqv//SgEKICAgICAgAAAA/ABB
RzI3MTdRUzEAICAgAkcCAyf0RpCFBFpbXCMJBweDAQAAaBoAAAEFTKoA4wXAAOYGBwFgWwBw4gCg
oKAoUDAgNQAdTjEAABhZXgCgoKAoUDAgNQAdTjEAAB4AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAArHASeQAAAwE8ugMBBP8JoAAvgCAAnwUoAAIABACs
4gAA/wmgAC+AIACfBSgAAgAEAFsJAQD/CYsALwAfAJ8FJwACAAUABwAKCIEACAQABAIQAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAH+Q
B64
  echo "5557090b20ab6b73696baa2b592daa898652284d47e82e26ae701e333639bdf8  $fw/edid/monitor_2k.bin" | sha256sum -c --quiet || die "EDID hỏng"

  # thư mục firmware riêng trong RAM, vì /lib/firmware trên live có thể chỉ đọc
  printf %s $fw > /sys/module/firmware_class/parameters/path
  for s in "${dp[@]}"; do
    c=${s%/status}; c=${c##*/}; val+="${val:+,}${c#card*-}:edid/monitor_2k.bin"
  done
  printf %s "$val" > $param

  echo "Màn hình sẽ tắt khoảng 2 giây..."
  for s in "${dp[@]}"; do   # giả lập rút/cắm cáp để desktop đọc lại mode
    echo off > "$s" || true; sleep 2; echo detect > "$s" || true
  done
  sleep 2
  for s in "${dp[@]}"; do echo "$s: $(wc -c < "${s%status}edid") byte (cần 384), mode cao nhất: $(head -n1 "${s%status}modes")"; done
  echo "Chưa đổi độ phân giải thì chọn trong Display Settings, hoặc rút cáp DP ra cắm lại."
}
main
