#!/usr/bin/env bash
# Open the Headlamp k8s dashboard in the host browser, already logged in.
#
# Retrieves the Headlamp access token and starts a detached local auth proxy
# (headlamp_auth_proxy.js, reused if already running) that runs
# `kubectl port-forward svc/headlamp` and injects the token into every request,
# then opens the dashboard URL in the host browser via the VS Code remote helper.
#
# Usage:
#   ./open_headlamp.sh [INFRA_ENV]
#
# Optional positional args (or env vars of the same name):
#   INFRA_ENV            — dev | prod (default: prod)
#
# Optional env var overrides:
#   LOCAL_PORT           — local port to serve Headlamp on (default: 8480)
#   KUBECONFIG           — path to kubeconfig
#                          (default: /workspaces/infra/tofu/envs/<INFRA_ENV>/kubeconfig)
set -euo pipefail
trap 'rc=$?; echo "ERROR: $BASH_SOURCE:$LINENO: \`${BASH_COMMAND}\` exited with $rc" >&2' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---------------------------------------------------------------------------
# Parameters
# ---------------------------------------------------------------------------
INFRA_ENV="${INFRA_ENV:-${1:-prod}}"
case "$INFRA_ENV" in dev|prod) ;;
    *) echo "INFRA_ENV must be dev|prod, got: '${INFRA_ENV}'" >&2; exit 1;;
esac

LOCAL_PORT="${LOCAL_PORT:-8480}"
ENV_DIR="/workspaces/infra/tofu/envs/${INFRA_ENV}"
# devcontainer sets KUBECONFIG=./kubeconfig (relative), so always resolve it against the env dir
if [[ -z "${KUBECONFIG:-}" || "${KUBECONFIG}" == "./kubeconfig" ]]; then
    KUBECONFIG="${ENV_DIR}/kubeconfig"
fi
export KUBECONFIG
if [[ ! -f "$KUBECONFIG" ]]; then
    echo "kubeconfig not found: $KUBECONFIG" >&2
    exit 1
fi

NAMESPACE="headlamp"
URL="http://localhost:${LOCAL_PORT}"
PROXY_LOG="/tmp/headlamp-proxy-${INFRA_ENV}.log"
PROXY_PID="/tmp/headlamp-proxy-${INFRA_ENV}.pid"
# env + proxy code hash: a running proxy is reused only if it serves this env with the current code
PROXY_ID="${INFRA_ENV}-$(sha256sum "${SCRIPT_DIR}/headlamp_auth_proxy.js" | cut -c1-12)"

port_open() {
    (exec 3<>"/dev/tcp/127.0.0.1/${LOCAL_PORT}") 2>/dev/null
}

# value of the X-Headlamp-Auth-Proxy header served on LOCAL_PORT (empty if not our proxy)
proxy_id() {
    curl -s -o /dev/null -D - --max-time 5 "${URL}/config" \
        | tr -d '\r' | awk -F': ' 'tolower($1) == "x-headlamp-auth-proxy" {print $2}'
}

# PIDs listening on LOCAL_PORT (only processes visible in this container/user)
port_pids() {
    { ss -ltnpH "sport = :${LOCAL_PORT}" 2>/dev/null || true; } \
        | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u || true
}

# Frees LOCAL_PORT by stopping a stale headlamp port-forward or auth proxy (e.g. of another env).
# Refuses to touch anything else.
free_port() {
    local pids pid cmd
    pids="$(port_pids)"
    if [[ -z "$pids" ]]; then
        echo "port ${LOCAL_PORT} is used by a process outside this container (or another user);" \
             "stop it or set LOCAL_PORT." >&2
        exit 1
    fi
    for pid in $pids; do
        cmd="$(tr '\0' ' ' <"/proc/${pid}/cmdline" 2>/dev/null || true)"
        if [[ ! "$cmd" =~ kubectl\ .*port-forward.*svc/headlamp|headlamp_auth_proxy\.js ]]; then
            echo "port ${LOCAL_PORT} is used by an unrelated process (pid ${pid}: ${cmd:-?});" \
                 "stop it or set LOCAL_PORT." >&2
            exit 1
        fi
    done
    for pid in $pids; do
        echo "stopping stale headlamp process on port ${LOCAL_PORT} (pid ${pid}: $(tr '\0' ' ' <"/proc/${pid}/cmdline" 2>/dev/null || true))"
        kill "$pid" 2>/dev/null || true
    done
    for _i in $(seq 1 20); do
        port_open || return 0
        sleep 0.5
    done
    echo "port ${LOCAL_PORT} is still in use after stopping pid(s): ${pids}" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Auth proxy + port-forward (detached; reused if already running for this env,
# stale headlamp port-forwards/proxies on the port are stopped)
# ---------------------------------------------------------------------------
if port_open && [[ "$(proxy_id || true)" == "$PROXY_ID" ]]; then
    echo "headlamp auth proxy (${INFRA_ENV}) already running on port ${LOCAL_PORT} — reusing it."
else
    # fetch the token before freeing the port, so an unreachable cluster doesn't kill a working forward
    TOKEN="$(kubectl -n "$NAMESPACE" get secret headlamp-token -o jsonpath='{.data.token}' | base64 -d)"
    if [[ -z "$TOKEN" ]]; then
        echo "headlamp-token secret is empty" >&2
        exit 1
    fi

    if port_open; then
        free_port
    fi

    echo "starting headlamp auth proxy on port ${LOCAL_PORT} (log: ${PROXY_LOG}) ..."
    HEADLAMP_TOKEN="$TOKEN" LISTEN_PORT="$LOCAL_PORT" NAMESPACE="$NAMESPACE" PROXY_ID="$PROXY_ID" \
        setsid nohup node "${SCRIPT_DIR}/headlamp_auth_proxy.js" >"$PROXY_LOG" 2>&1 </dev/null &
    echo $! >"$PROXY_PID"
    disown
    unset TOKEN
    for _i in $(seq 1 60); do
        [[ "$(proxy_id || true)" == "$PROXY_ID" ]] && break
        sleep 0.5
    done
    if [[ "$(proxy_id || true)" != "$PROXY_ID" ]]; then
        echo "headlamp auth proxy did not come up on port ${LOCAL_PORT}:" >&2
        cat "$PROXY_LOG" >&2
        exit 1
    fi
fi

# ---------------------------------------------------------------------------
# Open in host browser
# ---------------------------------------------------------------------------
# VS Code integrated terminals set $BROWSER to a helper that opens URLs on the host.
# Outside of them (e.g. plain `docker exec`), locate the helper and the newest IPC socket.
open_url() {
    if [[ -n "${BROWSER:-}" ]]; then
        "$BROWSER" "$1" && return 0
    fi
    local helper sock
    helper="$(ls -t "$HOME"/.vscode-server/bin/*/bin/helpers/browser.sh 2>/dev/null | head -1 || true)"
    sock="${VSCODE_IPC_HOOK_CLI:-$(ls -t /tmp/vscode-ipc-*.sock 2>/dev/null | head -1 || true)}"
    if [[ -n "$helper" && -n "$sock" ]]; then
        VSCODE_IPC_HOOK_CLI="$sock" "$helper" "$1" && return 0
    fi
    return 1
}

echo
echo "=== headlamp (${INFRA_ENV}) ==="
echo "  url:   ${URL}  (authenticated automatically)"
echo

if open_url "$URL" >/dev/null 2>&1; then
    echo "opened ${URL} in host browser."
else
    echo "could not open host browser automatically; open ${URL} manually." >&2
fi
if [[ -f "$PROXY_PID" ]]; then
    echo "to stop the proxy and port-forward: kill \$(cat ${PROXY_PID})"
fi
