#!/bin/bash
# Run Omarchy's usage collectors, except Codex, which this plugin patches
# because current Codex CLIs reject `-a untrusted`.

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
codex_collector="$here/omarchy-agent-usage-codex"

flags=()
only=()
except_codex=false
other_excepts=()

while [[ $# -gt 0 ]]; do
  case "$1" in
  --force | --limits-only)
    flags+=("$1")
    ;;
  --except)
    if [[ ${2:-} == codex ]]; then
      except_codex=true
    else
      other_excepts+=("--except" "$2")
    fi
    shift
    ;;
  *)
    only+=("$1")
    ;;
  esac
  shift
done

wanted_codex=true
if [[ $except_codex == true ]]; then
  wanted_codex=false
elif ((${#only[@]} > 0)); then
  wanted_codex=false
  for agent in "${only[@]}"; do
    [[ $agent == codex ]] && wanted_codex=true
  done
fi

others=()
for agent in "${only[@]}"; do
  [[ $agent == codex ]] && continue
  others+=("$agent")
done

status=0
packaged_update="${OMARCHY_PATH:-/usr/share/omarchy}/bin/omarchy-agent-usage-update"
if ((${#only[@]} == 0)) || ((${#others[@]} > 0)); then
  "$packaged_update" "${flags[@]}" --except codex "${other_excepts[@]}" "${others[@]}" || status=1
fi

if [[ $wanted_codex == true ]]; then
  usage_dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/agents/usage"
  mkdir -p "$usage_dir"
  if ! record=$("$codex_collector" "${flags[@]}"); then
    echo "ant.agents: Codex collector failed" >&2
    exit 1
  fi
  if [[ -z $record ]] || ! jq -e . >/dev/null 2>&1 <<<"$record"; then
    echo "ant.agents: Codex collector returned invalid JSON" >&2
    exit 1
  fi
  tmp=$(mktemp "$usage_dir/.codex.XXXXXX")
  printf '%s\n' "$record" >"$tmp"
  mv "$tmp" "$usage_dir/codex.json"
fi

exit "$status"
