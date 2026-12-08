#!/usr/bin/env bash
# Copies what changed in the audio bucket since the bulk copy, from DigitalOcean Spaces to
# dembrane-prod-uploads, then checks that nothing is missing. Needs rclone remotes `do` (Spaces
# read key) and `scw` (the dembrane-prod-app key) in ~/.config/rclone/rclone.conf. Run twice at
# the switch: while the app still runs, and once more after it stops.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=step.sh
. ./step.sh
step audio_delta rclone copy do:dbr-echo-prod-uploads scw:dembrane-prod-uploads --transfers 32 --checkers 16 --tpslimit 150 --tpslimit-burst 0 --update --stats 30s --stats-one-line --log-file ~/copy/audio.log --log-level NOTICE --retries 3
step audio_verify rclone check do:dbr-echo-prod-uploads scw:dembrane-prod-uploads --one-way --checkers 16 --tpslimit 150 --missing-on-dst ~/copy/missing.txt --log-file ~/copy/audio_check.log --log-level NOTICE
echo AUDIO_DONE >>~/copy/steps.log
