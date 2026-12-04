#!/bin/sh
# 웹 앱(저장소 맨 위의 index.html 등)을 아이폰 앱 안에 복사한다. 빌드하기 전에 한 번 실행.
set -e
cd "$(dirname "$0")"
mkdir -p Web
for f in index.html manifest.webmanifest icon-180.png icon-192.png icon-512.png icon-512-maskable.png; do
  cp "../$f" Web/
done
echo "웹 파일 복사 완료: $(grep -o "const VER='[^']*'" Web/index.html)"
