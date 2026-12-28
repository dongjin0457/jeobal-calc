#!/usr/bin/env bash
# 제없알 계산기 APK 빌드 스크립트
# 안드로이드 SDK 없이 apktool + uber-apk-signer 로 빌드합니다. JDK 만 있으면 됩니다.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="$ROOT/build"
TOOLS="$ROOT/build/tools"
APKTOOL_VER="2.12.0"
SIGNER_VER="1.3.0"

KEYSTORE="${KEYSTORE:-$ROOT/release.keystore}"
KS_PASS="${KS_PASS:-changeit}"
KS_ALIAS="${KS_ALIAS:-jeobal}"

mkdir -p "$TOOLS"

echo "==> 빌드 도구 준비"
[ -f "$TOOLS/apktool.jar" ] || curl -fsSL -o "$TOOLS/apktool.jar" \
  "https://github.com/iBotPeaches/Apktool/releases/download/v$APKTOOL_VER/apktool_$APKTOOL_VER.jar"
[ -f "$TOOLS/signer.jar" ] || curl -fsSL -o "$TOOLS/signer.jar" \
  "https://github.com/patrickfav/uber-apk-signer/releases/download/v$SIGNER_VER/uber-apk-signer-$SIGNER_VER.jar"

echo "==> 웹 소스를 앱 에셋으로 복사"
cp "$ROOT/index.html" "$ROOT/app/assets/index.html"

echo "==> APK 빌드"
rm -f "$BUILD/unsigned.apk" "$BUILD/fixed.apk"
rm -rf "$BUILD/signed"
java -jar "$TOOLS/apktool.jar" b "$ROOT/app" -o "$BUILD/unsigned.apk"

# apktool 이 만든 APK 는 resources.arsc 가 압축되어 있어서
# 안드로이드 11 이상에서 "앱이 설치되지 않음" 오류가 납니다.
# 무압축으로 다시 넣고 4바이트 정렬을 맞춥니다.
echo "==> resources.arsc 무압축 재패킹"
python3 - "$BUILD/unsigned.apk" "$BUILD/fixed.apk" <<'PY'
import sys, zipfile
src = zipfile.ZipFile(sys.argv[1])
out = zipfile.ZipFile(sys.argv[2], 'w')
for i in src.infolist():
    if i.filename.startswith('META-INF/'):
        continue
    ni = zipfile.ZipInfo(i.filename, date_time=i.date_time)
    ni.external_attr, ni.create_system = i.external_attr, i.create_system
    ct = zipfile.ZIP_STORED if i.filename == 'resources.arsc' else zipfile.ZIP_DEFLATED
    out.writestr(ni, src.read(i.filename), compress_type=ct)
out.close(); src.close()
print("  resources.arsc -> STORED")
PY

if [ ! -f "$KEYSTORE" ]; then
  echo "==> 서명 키가 없어 새로 만듭니다: $KEYSTORE"
  echo "    (기존 설치본에 업데이트하려면 반드시 같은 키를 계속 써야 합니다)"
  keytool -genkeypair -v -keystore "$KEYSTORE" -alias "$KS_ALIAS" \
    -keyalg RSA -keysize 2048 -validity 10950 \
    -storepass "$KS_PASS" -keypass "$KS_PASS" \
    -dname "CN=Jeobal Calculator, OU=Personal, O=Jeobal, C=KR"
fi

echo "==> 서명"
java -jar "$TOOLS/signer.jar" --apks "$BUILD/fixed.apk" --out "$BUILD/signed" \
  --ks "$KEYSTORE" --ksAlias "$KS_ALIAS" --ksPass "$KS_PASS" --ksKeyPass "$KS_PASS"

RESULT="$(ls "$BUILD/signed"/*.apk | head -1)"
echo
echo "완료: $RESULT"
ls -lh "$RESULT"
