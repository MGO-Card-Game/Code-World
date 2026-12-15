#!/bin/sh
# Keep the retired entry point fail-closed for old deployment jobs.
echo "Web 发布已停止。Godot 独立房间服请使用 scripts/build/deploy-room.ps1。" >&2
exit 1
