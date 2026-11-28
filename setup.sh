#!/usr/bin/env bash
# setup.sh — 1-command native Claude Code setup in Russia without VPN (AggreGate AI)
# Uses native Anthropic Messages API (POST /v1/messages) — no claude-code-router required.
# License: MIT

set -euo pipefail

readonly SCRIPT_VERSION="1.0.0"
readonly MARKER_START="# >>> aggregate-claude-code >>>"
readonly MARKER_END="# <<< aggregate-claude-code <<<"
readonly URL_DIRECT="https://api.aggregate.surf"
readonly URL_CF="https://gw.aggregate.surf"

DRY_RUN=0
SKIP_CHECK=0
UNINSTALL=0
API_KEY=""
GATEWAY="direct"
TARGET_SHELL=""
RC_FILE=""

print_usage() {
  cat <<'EOF'
Usage: setup.sh [OPTIONS]

Configure native Claude Code (POST /v1/messages) for Russia/CIS without VPN.

Options:
  --key <sk-ag-...>        AggreGate AI API key (prompts interactively if omitted)
  --gateway <direct|cf>    Gateway route:
                             direct — https://api.aggregate.surf (default, fastest in RU)
                             cf     — https://gw.aggregate.surf (Cloudflare, for VPN/abroad)
  --shell <bash|zsh>       Target shell profile (~/.bashrc or ~/.zshrc). Auto-detected by default.
  --rc-file <path>         Override target shell profile path explicitly.
  --dry-run                Validate settings & show planned changes without editing any files.
  --skip-check             Skip live HTTP reachability check to /v1/models/status.
  --uninstall              Remove the AggreGate Claude Code block from your shell profile.
  -h, --help               Show this help message.

Examples:
  bash setup.sh --key sk-ag-your-key
  bash setup.sh --dry-run --key sk-ag-demo123
  bash setup.sh --gateway cf --shell zsh --key sk-ag-your-key
  bash setup.sh --uninstall
EOF
}

log_info() {
  printf '[info]  %s\n' "$1"
}

log_ok() {
  printf '[ok]    %s\n' "$1"
}

log_warn() {
  printf '[warn]  %s\n' "$1" >&2
}

log_err() {
  printf '[error] %s\n' "$1" >&2
}

mask_key() {
  local key="$1"
  local len="${#key}"
  if (( len <= 10 )); then
    printf '%s***' "${key:0:4}"
  else
    printf '%s***%s' "${key:0:8}" "${key: -4}"
  fi
}

escape_double_quoted() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//\$/\\\$}"
  s="${s//\`/\\\`}"
  printf '%s' "$s"
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --dry-run)
        DRY_RUN=1
        shift
        ;;
      --skip-check)
        SKIP_CHECK=1
        shift
        ;;
      --uninstall)
        UNINSTALL=1
        shift
        ;;
      --key)
        if (( $# < 2 )); then
          log_err "--key requires a value (e.g. --key sk-ag-...)"
          exit 2
        fi
        API_KEY="$2"
        shift 2
        ;;
      --key=*)
        API_KEY="${1#*=}"
        shift
        ;;
      --gateway)
        if (( $# < 2 )); then
          log_err "--gateway requires 'direct' or 'cf'"
          exit 2
        fi
        GATEWAY="$2"
        shift 2
        ;;
      --gateway=*)
        GATEWAY="${1#*=}"
        shift
        ;;
      --shell)
        if (( $# < 2 )); then
          log_err "--shell requires 'bash' or 'zsh'"
          exit 2
        fi
        TARGET_SHELL="$2"
        shift 2
        ;;
      --shell=*)
        TARGET_SHELL="${1#*=}"
        shift
        ;;
      --rc-file)
        if (( $# < 2 )); then
          log_err "--rc-file requires a file path"
          exit 2
        fi
        RC_FILE="$2"
        shift 2
        ;;
      --rc-file=*)
        RC_FILE="${1#*=}"
        shift
        ;;
      -h|--help)
        print_usage
        exit 0
        ;;
      *)
        log_err "Unknown option: $1"
        print_usage >&2
        exit 2
        ;;
    esac
  done
}

resolve_base_url() {
  case "$GATEWAY" in
    direct)
      printf '%s' "$URL_DIRECT"
      ;;
    cf)
      printf '%s' "$URL_CF"
      ;;
    *)
      log_err "Invalid --gateway value '$GATEWAY'. Expected 'direct' or 'cf'."
      exit 2
      ;;
  esac
}

resolve_rc_file() {
  if [[ -n "$RC_FILE" ]]; then
    printf '%s' "$RC_FILE"
    return
  fi

  local sh_name="$TARGET_SHELL"
  if [[ -z "$sh_name" ]]; then
    sh_name="$(basename "${SHELL:-bash}")"
  fi

  case "$sh_name" in
    zsh)
      printf '%s/.zshrc' "$HOME"
      ;;
    bash)
      printf '%s/.bashrc' "$HOME"
      ;;
    *)
      if [[ -n "$TARGET_SHELL" ]]; then
        log_err "Unsupported --shell '$TARGET_SHELL'. Use 'bash', 'zsh', or '--rc-file <path>'."
        exit 2
      fi
      log_warn "Unrecognized default shell '$sh_name'; falling back to $HOME/.bashrc"
      printf '%s/.bashrc' "$HOME"
      ;;
  esac
}

check_endpoint() {
  local base_url="$1"
  local status_url="${base_url}/v1/models/status"

  if (( SKIP_CHECK == 1 )); then
    log_info "Skipping HTTP reachability check (--skip-check)."
    return 0
  fi

  log_info "Checking gateway without VPN: ${status_url}"

  if command -v curl >/dev/null 2>&1; then
    local out http_code time_s
    if out="$(curl -sS --max-time 6 --connect-timeout 4 -o /dev/null -w '%{http_code} %{time_total}' "$status_url" 2>/dev/null)"; then
      http_code="${out%% *}"
      time_s="${out#* }"
      if [[ "$http_code" == "200" ]]; then
        log_ok "Gateway reachable (HTTP ${http_code}, ${time_s}s): ${base_url}"
        return 0
      fi
      log_warn "Gateway returned HTTP ${http_code} (${time_s}s) at ${status_url}"
    else
      log_warn "Could not reach ${status_url} within 6s."
    fi
  elif command -v python3 >/dev/null 2>&1; then
    if python3 - "$status_url" <<'PY' >/dev/null 2>&1
import sys, urllib.request
req = urllib.request.Request(sys.argv[1], headers={"User-Agent": "claude-code-ru-setup/1.0"})
with urllib.request.urlopen(req, timeout=6) as r:
    sys.exit(0 if r.status == 200 else 1)
PY
    then
      log_ok "Gateway reachable (HTTP 200): ${base_url}"
      return 0
    else
      log_warn "Could not reach ${status_url} via python3."
    fi
  else
    log_warn "Neither curl nor python3 found — skipping HTTP connectivity probe."
    return 0
  fi

  if [[ "$GATEWAY" == "direct" ]]; then
    log_warn "Tip: if you are behind VPN or abroad, retry with: --gateway cf (${URL_CF})"
  fi
  if (( DRY_RUN == 1 )); then
    log_info "[dry-run] Continuing despite unreachable gateway."
  fi
  return 0
}

check_claude_cli() {
  if command -v claude >/dev/null 2>&1; then
    local claude_path claude_ver
    claude_path="$(command -v claude)"
    claude_ver="$(claude --version 2>/dev/null | head -n 1 || true)"
    log_ok "Claude Code CLI found: ${claude_path}${claude_ver:+ (${claude_ver})}"
  else
    log_warn "Claude Code CLI ('claude') not found in PATH."
    log_info "Install it with: npm install -g @anthropic-ai/claude-code"
  fi
}

prompt_api_key_if_needed() {
  if [[ -n "$API_KEY" ]]; then
    return 0
  fi

  if [[ ! -t 0 ]]; then
    log_err "No --key provided and stdin is not interactive. Pass --key sk-ag-..."
    exit 2
  fi

  printf 'Enter your AggreGate AI API key (sk-ag-...): '
  read -r -s API_KEY
  printf '\n'
}

validate_api_key() {
  if [[ -z "$API_KEY" ]]; then
    log_err "API key cannot be empty. Get one at https://aggregate.surf/register?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup"
    exit 2
  fi
  if [[ "$API_KEY" == *$'\n'* || "$API_KEY" == *$'\r'* ]]; then
    log_err "API key must be a single line without newline characters."
    exit 2
  fi
  if [[ "$API_KEY" != sk-ag-* ]]; then
    log_warn "Key does not start with 'sk-ag-'. Continuing, but double-check your AggreGate API key."
  fi
}

strip_managed_block() {
  local src_file="$1"
  local dst_file="$2"
  if [[ ! -f "$src_file" ]]; then
    : > "$dst_file"
    return 0
  fi
  awk -v start="$MARKER_START" -v end="$MARKER_END" '
    $0 == start { skipping = 1; next }
    skipping && $0 == end { skipping = 0; next }
    !skipping { lines[++n] = $0 }
    END {
      while (n > 0 && lines[n] ~ /^[[:space:]]*$/) { n-- }
      for (i = 1; i <= n; i++) { print lines[i] }
    }
  ' "$src_file" > "$dst_file"
}

write_profile_block() {
  local rc_path="$1"
  local base_url="$2"
  local api_key="$3"

  local esc_url esc_key masked_key
  esc_url="$(escape_double_quoted "$base_url")"
  esc_key="$(escape_double_quoted "$api_key")"
  masked_key="$(mask_key "$api_key")"

  if (( DRY_RUN == 1 )); then
    log_info "[dry-run] Would update ${rc_path} idempotently (no files modified):"
    cat <<EOF
${MARKER_START}
export ANTHROPIC_BASE_URL="${esc_url}"
export ANTHROPIC_AUTH_TOKEN="${masked_key}"
${MARKER_END}
EOF
    return 0
  fi

  local parent_dir tmp_file
  parent_dir="$(dirname "$rc_path")"
  mkdir -p "$parent_dir"

  tmp_file="$(mktemp "${parent_dir}/.aggregate-claude-rc.XXXXXX")"
  trap 'rm -f "${tmp_file:-}"' EXIT

  strip_managed_block "$rc_path" "$tmp_file"

  # Ensure trailing newline separation before appending block
  if [[ -s "$tmp_file" ]]; then
    printf '\n' >> "$tmp_file"
  fi

  cat >> "$tmp_file" <<EOF
${MARKER_START}
export ANTHROPIC_BASE_URL="${esc_url}"
export ANTHROPIC_AUTH_TOKEN="${esc_key}"
${MARKER_END}
EOF

  if [[ ! -f "$rc_path" ]]; then
    chmod 600 "$tmp_file"
  fi

  mv "$tmp_file" "$rc_path"
  trap - EXIT

  log_ok "Updated ${rc_path} idempotently (key: ${masked_key})."
}

remove_profile_block() {
  local rc_path="$1"
  if [[ ! -f "$rc_path" ]]; then
    log_info "Profile ${rc_path} does not exist — nothing to remove."
    return 0
  fi
  if ! grep -Fqx "$MARKER_START" "$rc_path"; then
    log_info "No AggreGate Claude Code block found in ${rc_path}."
    return 0
  fi
  if (( DRY_RUN == 1 )); then
    log_info "[dry-run] Would remove managed block (${MARKER_START} .. ${MARKER_END}) from ${rc_path}."
    return 0
  fi

  local parent_dir tmp_file
  parent_dir="$(dirname "$rc_path")"
  tmp_file="$(mktemp "${parent_dir}/.aggregate-claude-rc.XXXXXX")"
  trap 'rm -f "${tmp_file:-}"' EXIT

  strip_managed_block "$rc_path" "$tmp_file"
  mv "$tmp_file" "$rc_path"
  trap - EXIT
  log_ok "Removed AggreGate Claude Code block from ${rc_path}."
}

main() {
  parse_args "$@"

  printf 'AggreGate AI — Claude Code RU Setup v%s\n' "$SCRIPT_VERSION"
  printf 'Native POST /v1/messages (no VPN, no claude-code-router)\n\n'

  local rc_path
  rc_path="$(resolve_rc_file)"

  if (( UNINSTALL == 1 )); then
    remove_profile_block "$rc_path"
    exit 0
  fi

  local base_url
  base_url="$(resolve_base_url)"

  prompt_api_key_if_needed
  validate_api_key

  log_info "Gateway: ${GATEWAY} -> ${base_url}"
  log_info "Shell profile: ${rc_path}"
  log_info "API key: $(mask_key "$API_KEY")"

  check_endpoint "$base_url"
  check_claude_cli
  write_profile_block "$rc_path" "$base_url" "$API_KEY"

  printf '\n'
  if (( DRY_RUN == 1 )); then
    log_ok "[dry-run] Complete. No files were changed."
  else
    log_ok "Setup complete! Reload your shell and start Claude Code:"
    printf '  source "%s"\n' "$rc_path"
    printf '  claude\n'
  fi
}

main "$@"
