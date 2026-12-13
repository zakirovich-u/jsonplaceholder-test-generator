#!/usr/bin/env bash
#
# up_ollama.sh — поднимает ollama в docker, скачивает qwen3:4b
# и генерирует автотесты по prompt.txt в папку tests/
#
# Скрипт идемпотентный: можно запускать сколько угодно раз.
#
set -euo pipefail
cd "$(dirname "$0")"

CONTAINER="ollama"
PORT=11434
MODEL="qwen3:4b"
PROMPT_FILE="prompt.txt"
OUT_DIR="tests"
OUT_FILE="$OUT_DIR/test_jsonplaceholder_api.py"

[ -f "$PROMPT_FILE" ] || { echo "Нет файла $PROMPT_FILE"; exit 1; }

# ---------- 1. Контейнер ollama ----------
if [ -n "$(docker ps -q -f name="^${CONTAINER}$")" ]; then
  echo "==> Контейнер '${CONTAINER}' уже запущен"
elif [ -n "$(docker ps -aq -f name="^${CONTAINER}$")" ]; then
  echo "==> Запускаю существующий контейнер '${CONTAINER}'"
  docker start "$CONTAINER" >/dev/null
else
  echo "==> Создаю контейнер '${CONTAINER}' (порт ${PORT})"
  docker run -d --name "$CONTAINER" \
    -v ollama:/root/.ollama \
    -p "${PORT}:11434" \
    ollama/ollama >/dev/null
fi

# ---------- 2. Ждём готовности API ----------
echo -n "==> Жду API ollama"
for i in $(seq 1 60); do
  if curl -sf "http://localhost:${PORT}/api/tags" >/dev/null 2>&1; then
    echo " — готов"
    break
  fi
  echo -n "."
  sleep 1
  if [ "$i" -eq 60 ]; then
    echo
    echo "Таймаут: ollama не поднялась. Логи: docker logs $CONTAINER"
    exit 1
  fi
done

# ---------- 3. Модель (идемпотентно) ----------
echo "==> Проверяю модель ${MODEL}"
if ! docker exec "$CONTAINER" ollama list 2>/dev/null | grep -q "^${MODEL%%:*}"; then
  echo "==> Скачиваю ${MODEL} (~2.6 ГБ, может занять время)"
  docker exec "$CONTAINER" ollama pull "$MODEL"
else
  echo "==> Модель ${MODEL} уже на месте"
fi

# ---------- 4. Генерация тестов ----------
mkdir -p "$OUT_DIR"

PROMPT_JSON=$(python3 -c 'import json,sys; print(json.dumps(open(sys.argv[1]).read()))' "$PROMPT_FILE")

echo "==> Генерирую тесты через ${MODEL} (это может занять несколько минут на CPU)..."
HTTP_CODE=$(curl -s -o /tmp/ollama_gen_response.json -w '%{http_code}' \
  "http://localhost:${PORT}/api/generate" \
  -d "{\"model\": \"${MODEL}\", \"prompt\": ${PROMPT_JSON}, \"stream\": false, \"think\": false, \"options\": {\"num_ctx\": 16384, \"temperature\": 0.2}}")

if [ "$HTTP_CODE" != "200" ]; then
  echo "Ошибка API (HTTP ${HTTP_CODE}):"
  cat /tmp/ollama_gen_response.json
  exit 1
fi

python3 - "$OUT_FILE" <<'PY'
import json, re, sys

out_path = sys.argv[1]
with open("/tmp/ollama_gen_response.json") as f:
    data = json.load(f)

text = data.get("response", "")
blocks = re.findall(r"```python\n(.*?)```", text, re.S)
if not blocks:
    # модель не обернула ответ в fence — берём всё как есть
    blocks = [text]

# дедупликация: 4B иногда повторяет один и тот же блок несколько раз
deduped = []
seen = set()
for b in blocks:
    key = b.strip()
    if key not in seen:
        seen.add(key)
        deduped.append(b.strip())

code = "\n\n".join(deduped)
with open(out_path, "w") as f:
    f.write(code + "\n")
print(f"==> Записано в {out_path}: {len(code.splitlines())} строк")
PY

# ---------- 5. Проверка синтаксиса ----------
if python3 -m py_compile "$OUT_FILE" 2>/dev/null; then
  echo "==> Синтаксис OK"
else
  echo "!! Сгенерированный файл не компилируется — проверь ${OUT_FILE}"
  exit 1
fi

# ---------- 6. Реальный запуск тестов (по ТЗ: все тесты должны пройти) ----------
if [ ! -x .venv/bin/python ]; then
  echo "==> Создаю venv и ставлю pytest + requests"
  python3 -m venv .venv
  .venv/bin/pip install -q --upgrade pip pytest requests
fi

echo "==> Запускаю автотесты: ${OUT_FILE}"
if .venv/bin/python -m pytest "$OUT_FILE" -v; then
  echo "==> Готово: все автотесты успешно прошли"
else
  echo "!! Часть тестов упала — поправь prompt.txt и перезапусти скрипт"
  exit 1
fi