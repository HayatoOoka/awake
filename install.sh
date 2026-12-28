#!/bin/zsh
# Awake をこの Mac に入れる。入れ直し（更新）も同じコマンドでよい。
#
#   ./install.sh           スクリプトとアプリを入れて、アプリを起動する
#   ./install.sh --login   上に加えて、ログイン時にアプリを自動で起動するようにする
#
# 入れる場所:
#   ~/.local/bin/awake                         スリープ抑止を切り替えるスクリプト
#   ~/Applications/Awake.app                   メニューバーのアプリ
#   ~/Library/LaunchAgents/com.hooka.awake.plist   ログイン時の自動起動（--login のときだけ）
#
# スリープ抑止の状態（有効／無効）は変えない。

set -e

REPO=${0:A:h}
BIN=~/.local/bin/awake
APP=~/Applications/Awake.app
LABEL=com.hooka.awake
AGENT=~/Library/LaunchAgents/$LABEL.plist

case ${1:-} in
  ""|--login) ;;
  *) print -r -- "使い方: ./install.sh [--login]" >&2; exit 2 ;;
esac

if ! command -v swiftc >/dev/null; then
  print -r -- "swiftc がありません。先に xcode-select --install を実行してください。" >&2
  exit 1
fi

# 動いているアプリを止める（スクリプトを 30 秒おきに呼ぶので、入れ替えの間は止めておく）。
pkill -x Awake || true

# スクリプト。上書きではなく別ファイルに書いてから置き換える（-S）。
# 自動解除の見張りが古いスクリプトを実行中でも、読み違えを起こさないため。
mkdir -p ~/.local/bin
install -S -m 755 $REPO/bin/awake $BIN

# アプリ。コードも入れておき、どの版で作ったかを後から確かめられるようにする。
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
install -m 644 $REPO/app/Info.plist $APP/Contents/Info.plist
install -m 644 $REPO/app/main.swift $APP/Contents/Resources/main.swift
swiftc -O $REPO/app/main.swift -o $APP/Contents/MacOS/Awake
codesign --force -s - $APP

if [[ ${1:-} == --login ]]; then
  # ログイン時に open でアプリを起動する。すでに起動していれば何もしない。
  mkdir -p ~/Library/LaunchAgents
  cat > $AGENT <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- install.sh --login が作ったファイル。ログイン時にメニューバーのアプリ Awake を起動する。 -->
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>/usr/bin/open</string>
		<string>-g</string>
		<string>$APP</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
</dict>
</plist>
EOF
  launchctl bootout gui/$UID/$LABEL 2>/dev/null || true
  sleep 1
  launchctl bootstrap gui/$UID $AGENT
  print -r -- "入れました。ログイン時に自動で起動します。"
else
  open -g $APP
  print -r -- "入れました。ログイン時にも起動したいときは ./install.sh --login を実行してください。"
fi
