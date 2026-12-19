#!/bin/sh
# In "MiB tên số_tiến_trình" cho mỗi ứng dụng đang giữ VRAM (gộp theo tên), lớn nhất trước.
# Lấy từ bảng Processes của nvidia-smi (có cả tiến trình đồ hoạ G, không chỉ compute).
nvidia-smi 2>/dev/null | awk '/^\|[ ]+[0-9]+[ ]+[^ ]+[ ]+[^ ]+[ ]+[0-9]+[ ]+[CG+]+ .*MiB/{
    pid=$5; m=$(NF-1); sub(/MiB/,"",m); print pid, m }' |
while read -r pid mib; do
    n=$(basename "$(readlink "/proc/$pid/exe" 2>/dev/null)" 2>/dev/null)
    [ -z "$n" ] && n=$(cat "/proc/$pid/comm" 2>/dev/null)
    [ -z "$n" ] && n="pid$pid"
    echo "$n $mib"
done | awk '{m[$1]+=$2; c[$1]++} END{for(k in m) print m[k], k, c[k]}' | sort -rn
