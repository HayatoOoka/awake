#!/bin/zsh
# Awake をこの Mac から外す。install.sh が入れたものと、動作中の記録をすべて消す。
# スリープ抑止が有効なら、先に解除する。

BIN=~/.local/bin/awake
APP=~/Applications/Awake.app
LABEL=com.hooka.awake
AGENT=~/Library/LaunchAgents/$LABEL.plist
STATE=~/Library/Caches/awake

# アプリを先に止める（止めないと、スクリプトを呼び続ける）。
pkill -x Awake
[[ -x $BIN ]] && $BIN off >/dev/null
pkill -f 'awake _watch'

launchctl bootout gui/$UID/$LABEL 2>/dev/null
rm -f $AGENT $BIN
rm -rf $APP $STATE

print -r -- "外しました。"
