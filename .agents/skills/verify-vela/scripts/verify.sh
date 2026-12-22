#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
BASE="$ROOT/.artifacts/verify-vela"
ACTION="${1:-}"
RUN_ID="${2:-}"

readonly BUNDLE_ID="dev.john.vela.verify"
readonly OWNER="VelaVerify"
readonly APP_NAME="VelaPreview.app"
readonly LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

if [[ ! "$RUN_ID" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "error: RUN_ID must contain only letters, digits, dot, underscore, or hyphen" >&2
  exit 2
fi

RUN_DIR="$BASE/$RUN_ID"
SCRATCH="$RUN_DIR/scratch"
LOCK="$BASE/active-run"
APP="$SCRATCH/$APP_NAME"
BIN="$APP/Contents/MacOS/Vela"
CONFIG="$SCRATCH/config.json"
PROBE="$SCRATCH/window-probe"
PID_FILE="$SCRATCH/pid"
HASH_FILE="$SCRATCH/executable.sha256"
DRIVEN_FILE="$SCRATCH/driven"
DIST_APP="$ROOT/dist/Vela.app"
BACKUP_APP="$SCRATCH/original-Vela.app"
DIST_APP_STATE="$SCRATCH/dist-app-state"

usage() {
  echo "Usage: verify.sh {launch|doctor|drive|cleanup} RUN_ID [URL_QUERY CAPTURE_NAME]" >&2
  exit 2
}

process_command() {
  ps -p "$1" -o command= 2>/dev/null | sed 's/^[[:space:]]*//'
}

process_matches() {
  local pid="$1"
  local command
  command="$(process_command "$pid")"
  [[ "$command" == "$BIN" || "$command" == "$BIN "* ]]
}

find_app_pids() {
  local pid command
  while IFS=' ' read -r pid command; do
    [[ -n "$pid" && -n "$command" ]] || continue
    if [[ "$command" == "$BIN" || "$command" == "$BIN "* ]]; then
      printf '%s\n' "$pid"
    fi
  done < <(ps -axo pid=,command=)
}

read_swift() {
  if [[ -n "${VELA_SWIFT:-}" ]]; then
    printf '%s\n' "$VELA_SWIFT"
  elif [[ -x "$HOME/.local/share/vela-toolchain/usr/bin/swift" ]]; then
    printf '%s\n' "$HOME/.local/share/vela-toolchain/usr/bin/swift"
  else
    command -v swift
  fi
}

restore_dist_app() {
  [[ -f "$DIST_APP_STATE" ]] || return 0
  case "$(cat "$DIST_APP_STATE")" in
    present)
      rm -rf "$DIST_APP"
      ditto "$BACKUP_APP" "$DIST_APP"
      ;;
    absent)
      rm -rf "$DIST_APP"
      ;;
    *)
      echo "error: invalid dist app backup state" >&2
      return 1
      ;;
  esac
  rm -f "$DIST_APP_STATE"
}

stop_run_process() {
  local pid=""
  if [[ -f "$PID_FILE" ]]; then
    pid="$(cat "$PID_FILE")"
  else
    pid="$(find_app_pids | head -n 1 || true)"
  fi

  [[ -n "$pid" ]] || return 0
  if ! kill -0 "$pid" 2>/dev/null; then
    return 0
  fi
  if ! process_matches "$pid"; then
    echo "error: PID $pid no longer belongs to this run; refusing to signal it" >&2
    return 1
  fi

  kill -TERM "$pid"
  for _ in $(seq 1 50); do
    process_matches "$pid" || return 0
    sleep 0.1
  done
  echo "error: Vela preview PID $pid did not stop" >&2
  return 1
}

release_lock() {
  if [[ -f "$LOCK/run-id" ]] && [[ "$(cat "$LOCK/run-id")" == "$RUN_ID" ]]; then
    rm -f "$LOCK/run-id"
    rmdir "$LOCK"
  fi
}

cleanup_owned_run() {
  stop_run_process || return 1
  if [[ -d "$APP" ]]; then
    "$LSREGISTER" -u "$APP" >/dev/null 2>&1 || true
  fi
  restore_dist_app
  if [[ -d "$SCRATCH" ]]; then
    rm -rf "$SCRATCH"
  fi
  release_lock
}

doctor() {
  [[ -d "$SCRATCH" && -f "$PID_FILE" ]] || {
    echo "FAIL: no launched preview for run $RUN_ID" >&2
    return 1
  }
  local pid bundle_id expected_hash actual_hash
  pid="$(cat "$PID_FILE")"
  kill -0 "$pid" 2>/dev/null || {
    echo "FAIL: preview PID $pid is not running" >&2
    return 1
  }
  process_matches "$pid" || {
    echo "FAIL: PID $pid does not match this run's preview executable" >&2
    return 1
  }
  bundle_id="$(plutil -extract CFBundleIdentifier raw "$APP/Contents/Info.plist")"
  [[ "$bundle_id" == "$BUNDLE_ID" ]] || {
    echo "FAIL: expected bundle $BUNDLE_ID, found $bundle_id" >&2
    return 1
  }
  codesign --verify --strict "$APP"
  expected_hash="$(cat "$HASH_FILE")"
  actual_hash="$(shasum -a 256 "$BIN" | awk '{print $1}')"
  [[ "$actual_hash" == "$expected_hash" ]] || {
    echo "FAIL: preview executable changed after launch" >&2
    return 1
  }
  python3 -m json.tool "$CONFIG" >/dev/null
  echo "PASS: Vela preview PID $pid, bundle $bundle_id, signature, executable hash, and isolated config are valid"
}

start_preview() {
  local attempt pid alive
  rm -f "$PID_FILE"
  for attempt in 1 2 3; do
    open -n "$APP" --args --ui-test --config "$CONFIG"
    pid=""
    for _ in $(seq 1 50); do
      pid="$(find_app_pids | head -n 1 || true)"
      [[ -n "$pid" ]] && break
      sleep 0.1
    done
    if [[ -n "$pid" ]]; then
      alive=1
      for _ in $(seq 1 5); do
        sleep 0.1
        if ! process_matches "$pid" || ! kill -0 "$pid" 2>/dev/null; then
          alive=0
          break
        fi
      done
      if [[ "$alive" == 1 ]]; then
        printf '%s\n' "$pid" >"$PID_FILE"
        return 0
      fi
    fi
    sleep 0.2
  done
  echo "error: preview process did not start" >&2
  return 1
}

launch() {
  mkdir -p "$BASE" "$RUN_DIR"
  [[ ! -e "$SCRATCH" ]] || {
    echo "error: run scratch already exists: $SCRATCH" >&2
    return 1
  }
  mkdir "$LOCK" 2>/dev/null || {
    echo "error: another Vela verification run owns $LOCK" >&2
    return 1
  }
  printf '%s\n' "$RUN_ID" >"$LOCK/run-id"
  mkdir "$SCRATCH"
  trap 'status=$?; trap - EXIT; if [[ $status -ne 0 ]]; then cleanup_owned_run || true; fi; exit "$status"' EXIT

  if [[ -e "$DIST_APP" ]]; then
    [[ -d "$DIST_APP" && ! -L "$DIST_APP" ]] || {
      echo "error: expected $DIST_APP to be an app-bundle directory" >&2
      return 1
    }
    ditto "$DIST_APP" "$BACKUP_APP"
    printf 'present\n' >"$DIST_APP_STATE"
  else
    printf 'absent\n' >"$DIST_APP_STATE"
  fi

  make -C "$ROOT" app
  ditto "$DIST_APP" "$APP"
  restore_dist_app

  local plist swift swiftc sdk pid
  plist="$APP/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$plist"
  plutil -replace CFBundleName -string "$OWNER" "$plist"
  plutil -replace CFBundleDisplayName -string "$OWNER" "$plist"
  plutil -lint "$plist" >/dev/null
  codesign --force --sign - --identifier "$BUNDLE_ID" \
    --requirements "=designated => identifier \"$BUNDLE_ID\"" \
    --timestamp=none "$APP"
  codesign --verify --strict "$APP"

  printf '{}\n' >"$CONFIG"
  swift="$(read_swift)"
  swiftc="$(dirname "$swift")/swiftc"
  sdk="$(xcrun --show-sdk-path)"
  "$swiftc" -sdk "$sdk" "$ROOT/Scripts/window-probe.swift" -o "$PROBE"
  shasum -a 256 "$BIN" | awk '{print $1}' >"$HASH_FILE"

  start_preview
  pid="$(cat "$PID_FILE")"
  echo "READY: Vela preview PID $pid at $APP"
  trap - EXIT
}

drive() {
  local query="$3"
  local capture_name="$4"
  local url panel
  [[ "$query" =~ ^[A-Za-z0-9%._-]+$ ]] || {
    echo "error: URL_QUERY must be percent-encoded and contain only letters, digits, dot, underscore, or hyphen" >&2
    return 2
  }
  [[ "$capture_name" =~ ^[A-Za-z0-9._-]+$ ]] || {
    echo "error: CAPTURE_NAME must contain only letters, digits, dot, underscore, or hyphen" >&2
    return 2
  }
  [[ ! -e "$RUN_DIR/$capture_name.png" ]] || {
    echo "error: evidence already exists: $RUN_DIR/$capture_name.png" >&2
    return 1
  }
  if [[ -f "$DRIVEN_FILE" ]]; then
    stop_run_process
    sleep 0.2
    start_preview
  fi
  doctor "$RUN_ID"
  : >"$DRIVEN_FILE"
  url="vela://launcher?query=$query"
  printf 'ACTION: open -a "%s" "%s"\n' "$APP" "$url"
  open -a "$APP" "$url"

  panel=""
  for _ in $(seq 1 50); do
    panel="$("$PROBE" "$OWNER" | grep -E 'layer=3 .*bounds=[0-9.-]+,[0-9.-]+,680,420' || true)"
    [[ -n "$panel" ]] && break
    sleep 0.1
  done
  [[ -n "$panel" ]] || {
    echo "FAIL: VelaVerify launcher panel did not appear at 680x420" >&2
    return 1
  }
  screencapture -x "$RUN_DIR/$capture_name.png"
  [[ -s "$RUN_DIR/$capture_name.png" ]]
  echo "PASS: $panel"
  echo "PASS: captured $RUN_DIR/$capture_name.png"
}

case "$ACTION" in
  launch)
    [[ $# -eq 2 ]] || usage
    launch
    ;;
  doctor)
    [[ $# -eq 2 ]] || usage
    doctor
    ;;
  drive)
    [[ $# -eq 4 ]] || usage
    drive "$@"
    ;;
  cleanup)
    [[ $# -eq 2 ]] || usage
    if [[ -e "$LOCK" ]]; then
      [[ -f "$LOCK/run-id" && "$(cat "$LOCK/run-id")" == "$RUN_ID" ]] || {
        echo "error: active-run lock belongs to a different run; refusing cleanup" >&2
        exit 1
      }
      cleanup_owned_run
      echo "PASS: cleaned run $RUN_ID; evidence remains in $RUN_DIR"
    elif [[ -e "$SCRATCH" ]]; then
      echo "error: run scratch exists without its lock; inspect it before cleanup" >&2
      exit 1
    else
      echo "PASS: run $RUN_ID is already clean"
    fi
    ;;
  *)
    usage
    ;;
esac
