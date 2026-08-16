#!/bin/bash
# VMware guest Wayland -> X11 clipboard bridge（wl-clipboard 2.3.0 ext-data-control）
export DISPLAY="${DISPLAY:-:0}"
export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"
LOG=/tmp/vmware-bridge.log

exec /usr/local/bin/wl-paste --watch sh -c '
   data=$(cat)
   echo "[$(date +%H:%M:%S)] watch fired, data=[$data]" >> /tmp/vmware-bridge.log
   [ -z "$data" ] && exit 0
   if printf "%s" "$data" | grep -q "^file:"; then
      std=$(printf "%s" "$data" | sed "s|^file:\/*|file:///|; s|\r||g")
      cur=$(timeout 2 /usr/bin/xclip -o -selection clipboard -t text/uri-list 2>/dev/null | sed "s|\r||g")
      if [ "$std" != "$cur" ]; then
         printf "%s" "$std" | /usr/bin/xclip -selection clipboard -t text/uri-list
         echo "[$(date +%H:%M:%S)] mirrored uri-list" >> /tmp/vmware-bridge.log
      fi
   else
      cur=$(timeout 2 /usr/bin/xclip -o -selection clipboard 2>/dev/null)
      if [ "$data" != "$cur" ]; then
         printf "%s" "$data" | /usr/bin/xclip -selection clipboard
         echo "[$(date +%H:%M:%S)] mirrored text" >> /tmp/vmware-bridge.log
      fi
   fi
'
