#!/usr/bin/env bash

git clone https://github.com/tmux-plugins/tpm "$HOME/.cache/tmux/plugins/tpm"

F_pkg_install tmux

if F_isMac; then
	brew tap arl/arl
	brew install gitmux
else
	go install github.com/arl/gitmux@latest
fi
