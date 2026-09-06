#!/bin/bash
# List mise-installed, globally activated coding agents, or launch one
# without changing the Omarchy default. Used by the bar icon's right-click
# menu. Launch flags match omarchy-agent so a pick from the menu behaves
# like the keybinding for that same tool.

set -euo pipefail

# id|name|mise package|icon|iconFont|auth file
# Auth file, when set, must exist and hold a non-empty JSON object or the
# agent is treated as installed-but-signed-out and left off the menu. Left
# empty for agents whose sign-in file isn't verified (they show whenever
# installed, as before).
catalog() {
  cat <<EOF
pi|Pi|pi||omarchy|
omp|Oh My Pi|github:can1357/oh-my-pi||omarchy|
opencode|OpenCode|opencode||omarchy|$HOME/.local/share/opencode/auth.json
claude|Claude|claude|󰛄||$HOME/.claude/.credentials.json
codex|Codex|codex||omarchy|$HOME/.codex/auth.json
copilot|Copilot|copilot|||
crush|Crush|crush|󰋑||
gemini|Gemini|gemini|󰫢||
grok|Grok|npm:@xai-official/grok||omarchy|$HOME/.grok/auth.json
hermes|Hermes|hermes||omarchy|$HOME/.hermes/auth.json
EOF
}

is_stub_wrapper() {
  local bin=$1
  [[ -f $bin && -r $bin ]] || return 1
  grep -q 'MISE_MINIMUM_RELEASE_AGE' "$bin" 2>/dev/null && grep -q 'mise use -g' "$bin" 2>/dev/null
}

# Activated means the package is in the global mise tools and actually
# installed — not merely the Omarchy stub in ~/.local/bin that would
# install it on first run. A non-stub binary on PATH also counts.
is_activated() {
  local id=$1 pkg=$2
  local bin

  if [[ -n ${MISE_TOOLS:-} ]] && jq -e --arg pkg "$pkg" '
      .[$pkg] as $rows
      | ($rows | type == "array")
      and ($rows | any(.installed == true and .active == true))
    ' >/dev/null <<<"$MISE_TOOLS"; then
    return 0
  fi

  bin=$(command -v "$id" 2>/dev/null) || return 1
  if is_stub_wrapper "$bin"; then
    return 1
  fi
  return 0
}

# Signed in means the given auth file exists and holds a non-empty JSON
# object. An empty auth_file argument skips the check (agent has no
# verified sign-in file, so installed is treated as available, as before).
is_signed_in() {
  local auth_file=$1
  [[ -n $auth_file ]] || return 0
  [[ -f $auth_file ]] || return 1
  jq -e 'type == "object" and (keys | length > 0)' >/dev/null 2>&1 <"$auth_file"
}

list_agents() {
  local id name pkg icon icon_font auth_file
  local items=()

  MISE_TOOLS=$(mise ls -g --json 2>/dev/null || echo '{}')

  while IFS='|' read -r id name pkg icon icon_font auth_file; do
    [[ -n $id ]] || continue
    is_activated "$id" "$pkg" || continue
    is_signed_in "$auth_file" || continue
    items+=("$(jq -nc \
      --arg id "$id" \
      --arg name "$name" \
      --arg icon "$icon" \
      --arg iconFont "$icon_font" \
      '{id:$id, name:$name, icon:$icon, iconFont:$iconFont}')")
  done < <(catalog)

  if ((${#items[@]} == 0)); then
    printf '%s\n' '[]'
    return 0
  fi
  printf '%s\n' "${items[@]}" | jq -s '.'
}

launch_agent() {
  local agent=$1
  local command=()

  if omarchy-cmd-missing "$agent"; then
    echo "$agent is not installed" >&2
    exit 1
  fi

  # Bar clicks have no project cwd; start in Work like the agent keybinding.
  [[ -d $HOME/Work ]] && cd "$HOME/Work"

  case "$agent" in
  opencode)
    command=(opencode --auto)
    ;;
  gemini)
    command=(gemini --yolo)
    ;;
  copilot)
    command=(copilot --allow-all)
    ;;
  crush)
    command=(crush --yolo)
    ;;
  claude | grok)
    command=("$agent" --permission-mode bypassPermissions)
    ;;
  codex)
    command=(codex --dangerously-bypass-approvals-and-sandbox)
    ;;
  omp)
    command=(omp --auto-approve)
    ;;
  pi)
    command=(pi)
    ;;
  hermes)
    command=(hermes --yolo)
    ;;
  *)
    echo "Unsupported agent: $agent" >&2
    exit 1
    ;;
  esac

  exec omarchy-launch-tui --app-id=org.omarchy.agent "${command[@]}"
}

if [[ ${1:-} == --list ]]; then
  list_agents
  exit 0
fi

if (($# != 1)); then
  echo "Usage: $0 --list | <agent>" >&2
  exit 1
fi

launch_agent "$1"
