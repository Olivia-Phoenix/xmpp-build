#!/usr/bin/env bash
# Run CMake configure, build and test presets across the sibling XMPP
# repositories on Linux/WSL in dependency order.
set -uo pipefail

usage() {
    cat <<'EOF'
Usage: run-tests.sh [--preset NAME]... [--repo NAME]...

Runs cmake --preset / cmake --build --preset / ctest --preset for the chosen
(labels, presets) in dependency order. Without --preset or --repo, every
supported preset of every item runs. Both options may be repeated; --repo
keeps only items with a matching label and --preset intersects the requested
presets with each item's supported presets (items with an empty intersection
are skipped). The Linux/WSL dependency prefix is provisioned first if missing.

Items, in dependency order:
  regionq, xmpp-platform, op_hashtable, xmpp-i18n, xmpp-sqlite, xmpp-crypto,
  xmpp-persistence, xmpp-auth, StanzaParser, StanzaGenerator,
  XmppConnection, consumers, madrigal

Presets:
  linux-debug, linux-release, linux-asan, linux-tsan, linux-fuzz
EOF
}

presets=()
repos=()

while [ $# -gt 0 ]; do
    case "$1" in
        --preset)
            shift
            if [ $# -eq 0 ]; then
                echo "error: --preset requires a value" >&2
                usage >&2
                exit 2
            fi
            presets+=("$1")
            ;;
        --repo)
            shift
            if [ $# -eq 0 ]; then
                echo "error: --repo requires a value" >&2
                usage >&2
                exit 2
            fi
            repos+=("$1")
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown argument: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
    shift
done

root=$(cd "$(dirname "$0")/.." && pwd)
workspace=$(cd "$root/.." && pwd)
prefix="$HOME/.local/xmpp-deps"

labels=(regionq xmpp-platform op_hashtable xmpp-i18n xmpp-sqlite xmpp-crypto xmpp-persistence xmpp-auth StanzaParser StanzaGenerator XmppConnection consumers madrigal)
dirs=(regionq xmpp-platform op_hashtable xmpp-i18n xmpp-sqlite xmpp-crypto xmpp-persistence xmpp-auth StanzaParser StanzaGenerator XmppConnection xmpp-sqlite/tests/consumers madrigal)
all_presets=(linux-debug linux-release linux-asan linux-tsan linux-fuzz)

item_presets() {
    case "$1" in
        StanzaParser|StanzaGenerator|XmppConnection)
            echo "linux-debug linux-release linux-asan linux-tsan linux-fuzz"
            ;;
        consumers)
            echo "linux-debug"
            ;;
        *)
            echo "linux-debug linux-release linux-asan linux-tsan"
            ;;
    esac
}

contains() {
    local needle="$1"
    shift
    local item
    for item in "$@"; do
        if [ "$item" = "$needle" ]; then
            return 0
        fi
    done
    return 1
}

for preset in ${presets[@]+"${presets[@]}"}; do
    if ! contains "$preset" "${all_presets[@]}"; then
        echo "error: unknown preset: $preset" >&2
        exit 2
    fi
done
for repo in ${repos[@]+"${repos[@]}"}; do
    if ! contains "$repo" "${labels[@]}"; then
        echo "error: unknown repo: $repo" >&2
        exit 2
    fi
done

if [ ! -f "$prefix/lib/cmake/MbedTLS/MbedTLSConfig.cmake" ] || [ ! -f "$prefix/lib/cmake/expat-2.7.1/expat-config.cmake" ]; then
    echo "xmpp-deps missing under $prefix; provisioning"
    if ! bash "$root/scripts/provision-deps.sh"; then
        echo "error: provisioning failed" >&2
        exit 1
    fi
fi

passed=0
failed=0
failed_pairs=()

for i in "${!labels[@]}"; do
    label="${labels[$i]}"
    dir="${dirs[$i]}"

    if [ "${#repos[@]}" -gt 0 ] && ! contains "$label" "${repos[@]}"; then
        continue
    fi

    read -r -a supported <<<"$(item_presets "$label")"
    chosen=()
    if [ "${#presets[@]}" -gt 0 ]; then
        for preset in "${presets[@]}"; do
            if contains "$preset" "${supported[@]}"; then
                chosen+=("$preset")
            fi
        done
    else
        chosen=("${supported[@]}")
    fi

    for preset in ${chosen[@]+"${chosen[@]}"}; do
        echo
        echo "=== $label [$preset] ==="
        if (cd "$workspace/$dir" && cmake --preset "$preset" && cmake --build --preset "$preset" && ctest --preset "$preset" --output-on-failure); then
            echo "PASS $label $preset"
            passed=$((passed + 1))
        else
            echo "FAIL $label $preset" >&2
            failed=$((failed + 1))
            failed_pairs+=("$label $preset")
        fi
    done
done

echo
echo "Summary: $passed passed, $failed failed"
if [ "$failed" -gt 0 ]; then
    echo "Failed:"
    for pair in "${failed_pairs[@]}"; do
        echo "  $pair"
    done
    exit 1
fi
exit 0
