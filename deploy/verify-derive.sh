#!/bin/bash
# verify did derivation from the SSM seed on this instance
set -e
SEED_B64URL=$(aws ssm get-parameter --name /technocore/agent-seed --with-decryption --query Parameter.Value --output text)
SEED_HEX=$(python3 -c 'import sys,base64; print(base64.urlsafe_b64decode(sys.argv[1]+"="*(-len(sys.argv[1])%4)).hex())' "$SEED_B64URL")
KF=/tmp/tck.$$
printf '302e020100300506032b657004220420%s' "$SEED_HEX" | xxd -r -p > "$KF"
PUB_HEX=$(openssl pkey -in "$KF" -pubout -outform DER | tail -c 32 | xxd -p -c 64)

DID=$(python3 - "$PUB_HEX" <<'PY'
import sys
B58 = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
data = bytes.fromhex("ed01" + sys.argv[1])
n = int.from_bytes(data, "big")
out = ""
while n > 0:
    n, r = divmod(n, 58)
    out = B58[r] + out
print("did:key:z" + out)
PY
)

# sign+verify roundtrip with openssl on this box
# note: -rawin cannot read a pipe, it needs a real seekable file
printf 'lobby|123|roundtrip' > /tmp/tcmsg.$$
openssl pkeyutl -sign -inkey "$KF" -rawin -in /tmp/tcmsg.$$ > /tmp/tcsig.$$
openssl pkeyutl -verify -inkey "$KF" -sigfile /tmp/tcsig.$$ -rawin -in /tmp/tcmsg.$$

echo "DERIVED: $DID"
rm -f "$KF" /tmp/tcsig.$$ /tmp/tcmsg.$$
