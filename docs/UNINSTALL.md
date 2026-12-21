# Uninstalling TagOut

```sh
# 1. Quit the app (menu bar tag icon -> Quit) or:
pkill TagOut

# 2. Stop launch-at-login (if installed):
launchctl unload ~/Library/LaunchAgents/com.zhephree.tagout.plist
rm ~/Library/LaunchAgents/com.zhephree.tagout.plist

# 3. Remove the app:
rm -rf /Applications/TagOut.app   # or wherever you put it

# 4. Remove local state (optional — snapshots, backups, settings, logs):
rm -rf ~/Library/Application\ Support/TagOut
rm ~/Library/Preferences/com.zhephree.tagout.plist
rm -rf ~/Library/Logs/TagOut

# 5. Runner side (on your runner, optional):
# docker stop? No — the runner is shared infra. To fully remove:
#   ssh <your-runner> 'cd /opt/tagout/runner && sg docker -c "docker compose down -v"'
#   (also deletes the warm caches and copied auth — re-provision to use again)
#   sudo rm /etc/systemd/system/tagout-runner.service
```
