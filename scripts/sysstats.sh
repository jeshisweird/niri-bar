#!/bin/sh
# One snapshot of everything the bar polls from the system, on one line each:
#
#   1  cpu busy %
#   2  mem  "<used %> <used MiB> <total MiB>"
#   3  swap "<used MiB> <total MiB>"
#   4  cpu temp in degC
#   5  backlight %
#
# The bar used to run three separate Process objects on three separate timers
# for this (Cpu, Ram, Backlight), which meant about seven forks per tick and
# two of those ticks were `brightnessctl` invocations. One script, one process,
# one timer. Readings are clamped to always print five lines so the parser can
# count them positionally.

awk '/^cpu /{printf "%.0f\n", ($2+$4)*100/($2+$4+$5)}' /proc/stat

free -m | awk '
    /^Mem:/  {printf "%.0f %s %s\n", $3*100/$2, $3, $2}
    /^Swap:/ {printf "%s %s\n", $3, $2}
'

temp=$(awk '{printf "%.0f", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null)
echo "${temp:--1}"

backlight=-1
for f in /sys/class/backlight/*/brightness; do
    [ -r "$f" ] || continue
    read -r cur < "$f"
    read -r max < "${f%brightness}max_brightness"
    [ "${max:-0}" -gt 0 ] && backlight=$((cur * 100 / max))
    break
done
echo "$backlight"
