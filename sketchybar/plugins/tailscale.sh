#!/bin/bash
# Tailscale: pink when connected, dim when not; click for the machines and the switch
state=$(/usr/local/bin/tailscale status --json 2>/dev/null | jq -r '.BackendState // empty' 2>/dev/null)
if [ "$state" = Running ]; then
    sketchybar --set "$NAME" icon.color=0xffffc0e5
else
    sketchybar --set "$NAME" icon.color=0xffb3a7cb
fi
