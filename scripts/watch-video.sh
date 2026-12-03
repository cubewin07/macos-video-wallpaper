#!/bin/bash
# Records lock state and which wallpaper videos the Aerials extension holds open. Read-only, no admin needed.
last=""
end=$((SECONDS + ${1:-1800}))
while [ $SECONDS -lt $end ]; do
  locked=no
  ioreg -n Root -d1 | grep -q '"CGSSessionScreenIsLocked"=Yes' && locked=yes
  pid=$(pgrep -x WallpaperAerialsExtension | head -1)
  files=""
  [ -n "$pid" ] && files=$(lsof -a -p "$pid" -Fn 2>/dev/null | grep -E '\.(mov|mp4)$' | sed 's|.*/||' | sort | uniq -c | tr -s ' \n' ' ')
  now="locked=$locked open:[${files}]"
  [ "$now" != "$last" ] && echo "$(date +%H:%M:%S) $now" && last="$now"
  sleep 1
done
