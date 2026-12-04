#!/usr/bin/env bash
# 一次性创建 FunTR 的「固定签名证书」（自签名，免费，不需要苹果开发者账号）。
#
# 为什么需要：macOS 按「代码签名身份」记住输入监控 / 辅助功能权限。
# 临时（ad-hoc）签名每次重新编译哈希都会变，系统会把新包当成新 App，
# 导致每次更新都要重新授权。用同一张固定证书签名后，授权一次即可永久保留。
#
# 用法（在 Mac 上执行一次即可）：
#   bash packaging/create-macos-signing-cert.sh [备份目录，默认 ~/FunTR-signing]

set -euo pipefail

NAME="FunTR Code Signing"
OUT_DIR="${1:-$HOME/FunTR-signing}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
OPENSSL=/usr/bin/openssl

if [ "$(uname -s)" != "Darwin" ]; then
    echo "请在 Mac 上运行这个脚本。" >&2
    exit 1
fi

if security find-identity -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
    echo "钥匙串里已经有「${NAME}」证书，不需要重新创建。"
    exit 0
fi

mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.cnf" <<EOF
[ req ]
distinguished_name = dn
x509_extensions = ext
prompt = no
[ dn ]
CN = $NAME
[ ext ]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF

"$OPENSSL" req -x509 -newkey rsa:2048 -nodes -days 7300 \
    -config "$WORK/cert.cnf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem"

P12_PASSWORD="$("$OPENSSL" rand -hex 16)"
LEGACY=""
if "$OPENSSL" version | grep -q "^OpenSSL 3"; then LEGACY="-legacy"; fi
"$OPENSSL" pkcs12 -export $LEGACY -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -name "$NAME" -out "$OUT_DIR/funtr-signing.p12" -passout "pass:$P12_PASSWORD"

security import "$OUT_DIR/funtr-signing.p12" -k "$KEYCHAIN" -P "$P12_PASSWORD" -T /usr/bin/codesign

printf '%s\n' "$P12_PASSWORD" > "$OUT_DIR/p12-password.txt"
base64 < "$OUT_DIR/funtr-signing.p12" > "$OUT_DIR/funtr-signing.p12.base64.txt"
chmod 600 "$OUT_DIR"/*

echo "✅ 已创建并导入「${NAME}」证书。以后 ./packaging/build-app.sh 会自动用它签名。"
echo "📦 备份目录：$OUT_DIR"
