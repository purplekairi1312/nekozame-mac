#!/bin/bash
# the weather where the mac is (wttr.in finds the place from the connection), every
# 15 minutes; click for the Weather app. stays as it was when there's no answer
w=$(curl -s -m 10 'https://wttr.in/?format=j1') || exit 0
code=$(echo "$w" | jq -r '.current_condition[0].weatherCode // empty' 2>/dev/null)
temp=$(echo "$w" | jq -r '.current_condition[0].temp_C // empty' 2>/dev/null)
[ -n "$code" ] && [ -n "$temp" ] || exit 0
hour=$(date +%H)
night=0; { [ "$hour" -lt 7 ] || [ "$hour" -ge 19 ]; } && night=1
case "$code" in
    113) [ $night = 1 ] && icon=󰖔 || icon=󰖙 ;;              # clear
    116) [ $night = 1 ] && icon=󰼱 || icon=󰖕 ;;              # partly cloudy
    119|122) icon=󰖐 ;;                                       # cloudy
    143|248|260) icon=󰖑 ;;                                   # mist, fog
    200|386|389|392|395) icon=󰖓 ;;                           # thunder
    179|182|185|227|230|281|284|311|314|317|320|323|326|329|332|335|338|350|362|365|368|371|374|377) icon=󰖘 ;;  # snow, sleet
    299|302|305|308|356|359) icon=󰖖 ;;                       # heavy rain
    *) icon=󰖗 ;;                                             # rain, drizzle
esac
sketchybar --set "$NAME" icon="$icon" label="${temp}°C"
