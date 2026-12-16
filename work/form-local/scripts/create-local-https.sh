#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
FORM_CERT_DIR="$PWD/data/unified/tls"
FORM_LAN_IP="${FORM_PHONE_HOST:-127.0.0.1}"
umask 077
mkdir -p "$FORM_CERT_DIR"
if [ -f "$FORM_CERT_DIR/server.pem" ]; then
 echo 'Local HTTPS certificate already exists.'
 exit 0
fi
cat > "$FORM_CERT_DIR/ca.cnf" <<CONFIG
[req]
distinguished_name=dn
x509_extensions=ca
prompt=no
[dn]
CN=Form Mac Local CA
[ca]
basicConstraints=critical,CA:true
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
CONFIG
openssl req -x509 -newkey rsa:2048 -nodes -days 365 -keyout "$FORM_CERT_DIR/ca-key.pem" -out "$FORM_CERT_DIR/ca.pem" -config "$FORM_CERT_DIR/ca.cnf" 2>/dev/null
cat > "$FORM_CERT_DIR/server.cnf" <<CONFIG
[req]
distinguished_name=dn
prompt=no
[dn]
CN=Form on your Mac
[server]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:localhost,DNS:form-mac.local,IP:127.0.0.1,IP:$FORM_LAN_IP
CONFIG
openssl req -new -newkey rsa:2048 -nodes -keyout "$FORM_CERT_DIR/server-key.pem" -out "$FORM_CERT_DIR/server.csr" -config "$FORM_CERT_DIR/server.cnf" 2>/dev/null
openssl x509 -req -in "$FORM_CERT_DIR/server.csr" -CA "$FORM_CERT_DIR/ca.pem" -CAkey "$FORM_CERT_DIR/ca-key.pem" -CAcreateserial -days 365 -extfile "$FORM_CERT_DIR/server.cnf" -extensions server -out "$FORM_CERT_DIR/server.pem" 2>/dev/null
openssl x509 -in "$FORM_CERT_DIR/ca.pem" -outform DER -out "$FORM_CERT_DIR/form-mac-ca.cer"
openssl verify -CAfile "$FORM_CERT_DIR/ca.pem" "$FORM_CERT_DIR/server.pem"
