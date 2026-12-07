# shellcheck shell=bash
# Sourced by the other scripts. step <name> <command...> logs start, end and seconds to ~/copy/steps.log.
mkdir -p ~/copy
step() {
  local n=$1 s e rc
  shift
  s=$(date -u +%s)
  echo "$(date -u +%FT%TZ) START $n" >>~/copy/steps.log
  "$@"
  rc=$?
  e=$(date -u +%s)
  echo "$(date -u +%FT%TZ) END $n rc=$rc secs=$((e - s))" >>~/copy/steps.log
  return $rc
}
