#!/usr/bin/env bash

# 空闲 10 分钟锁屏，15 分钟熄屏，30 分钟挂起
exec swayidle -w \
timeout 600  'hyprlock -c ~/.config/niri/hyprlock.conf &' \
timeout 900  'niri msg action power-off-monitors' \
resume       'niri msg action power-on-monitors' \
timeout 1800 'systemctl suspend'
