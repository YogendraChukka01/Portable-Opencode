#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

command -v bash >/dev/null
a="${ROOT}/OpenCode-Portable/opencode.sh"
b="${ROOT}/OpenCode-Portable/opencode.bat"
test -f "$a"
test -f "$b"
test -f "$ROOT/README.md"
test -f "$ROOT/docs/architecture.svg"

bash -n "$a"
grep -q 'OPENCODE_VERSION' "$a"
grep -q 'OPENCODE_VERSION' "$b"
grep -q 'SHASUMS256.txt' "$a"
grep -q 'SHA256' "$b"
grep -q 'integrity' "$b"
grep -q 'musl' "$a"

echo "PASS: portable repository static verification"

# Exercise a same-version launch and an explicit version change without downloads.
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
cp "$a" "$fixture/opencode.sh"
mkdir -p "$fixture/stub"
cat > "$fixture/stub/ldd" <<'SH'
#!/bin/sh
echo glibc
SH
cat > "$fixture/stub/uname" <<'SH'
#!/bin/sh
echo x86_64
SH
cat > "$fixture/stub/curl" <<'SH'
#!/bin/sh
set -eu
case "$2" in
    https://registry.npmjs.org/opencode-linux-x64-glibc/2.0.0)
        printf '{"version":"2.0.0","integrity":"sha256-%s","tarball":"https://fixture.invalid/archive"}\n' "$FIXTURE_DIGEST" ;;
    https://fixture.invalid/archive)
        test "$3" = -o
        printf 'fixture tarball' > "$4" ;;
    *) echo "Unexpected network request: $2" >&2; exit 1 ;;
esac
SH
app="$fixture/opt/opencode-linux-glibc"
engine="$fixture/engine/node-linux-glibc/bin"
bin="$app/node_modules/opencode-linux-x64-glibc/bin/opencode"
mkdir -p "$engine" "$(dirname "$bin")"
printf '#!/bin/sh\nexit 0\n' > "$engine/node"
printf '#!/bin/sh\necho fixture-1.0.0\n' > "$bin"
printf '1.0.0\n' > "$app/OPENCODE_VERSION"
cat > "$engine/npm" <<'SH'
#!/bin/sh
set -eu
test "$1" = install
test "$3" = --prefix
path="$4/node_modules/opencode-linux-x64-glibc/bin/opencode"
printf '#!/bin/sh\necho fixture-2.0.0\n' > "$path"
chmod +x "$path"
SH
chmod +x "$fixture/stub/"* "$engine/"* "$bin"
export FIXTURE_DIGEST
FIXTURE_DIGEST="$(printf 'fixture tarball' | openssl dgst -sha256 -binary | openssl base64 -A)"
export PATH="$fixture/stub:$PATH"
OPENCODE_VERSION=1.0.0 bash "$fixture/opencode.sh" --version | grep -q '^fixture-1.0.0$'
OPENCODE_VERSION=2.0.0 bash "$fixture/opencode.sh" --version | grep -q '^fixture-2.0.0$'
test "$(cat "$app/OPENCODE_VERSION")" = 2.0.0
echo "PASS: pinned cache reuse and version change"
