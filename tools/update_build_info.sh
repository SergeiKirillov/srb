#!/bin/bash

set -e

BUILD_DATE=$(date '+%d.%m.%Y')
BUILD_TIME=$(date '+%H:%M')

cat > lib/build_info.dart <<EOF
// Автоматически созданный файл. Не редактировать вручную.

class BuildInfo {
  static const String date = '$BUILD_DATE';
  static const String time = '$BUILD_TIME';
}
EOF

echo "Build date: $BUILD_DATE"
echo "Build time: $BUILD_TIME"