
#!/bin/bash

set -e

cd "$(dirname "$0")/.."

# Обновляем информацию о сборке.
./tools/update_build_info.sh

# Запускаем Flutter с переданными параметрами.
flutter "$@"
