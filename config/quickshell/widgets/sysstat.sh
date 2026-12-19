#!/bin/sh
# In số liệu hệ thống mỗi 2 giây cho SysCard.qml. Mỗi lượt kết thúc bằng dòng "end".
hw=""
for h in /sys/class/hwmon/hwmon*; do [ "$(cat "$h/name" 2>/dev/null)" = k10temp ] && hw=$h; done
while :; do
    awk '/^cpu /{print "cpu", $2+$3+$4+$5+$6+$7+$8+$9, $5+$6; exit}' /proc/stat
    awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{print "mem", t*1024, (t-a)*1024}' /proc/meminfo
    awk 'NR>2{sub(/:/," "); if($1!="lo"){rx+=$2; tx+=$10}} END{print "net", rx, tx}' /proc/net/dev
    [ -n "$hw" ] && echo "ctemp $(cat "$hw/temp1_input")"
    df -B1 --output=used,size / | awk 'NR==2{print "disk", $1, $2}'
    echo end
    sleep 2
done
