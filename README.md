# jsonplaceholder-test-generator

Генерация API-автотестов (Python 3 + Pytest + Requests) локальной LLM через Ollama в Docker.

## Состав репозитория

| Файл | Назначение |
|---|---|
| [up_ollama.sh](up_ollama.sh) | Скрипт запуска: поднимает Ollama в Docker, скачивает модель, генерирует автотесты по промпту и запускает их |
| [prompt.txt](prompt.txt) | Промпт для генерации автотестов (правила, контракт API, few-shot пример, задание) |
| [tests/test_jsonplaceholder_api.py](tests/) | Сгенерированный моделью код автотестов (создаётся скриптом) |

## Выбор модели

Выбрана **Qwen3 4B** (`qwen3:4b`):

- Хорошее качество кодогенерации при малом размере (~2.6 ГБ) — реально работает на CPU;
- Явно поддерживает few-shot и отключение «размышлений» (`think: false`), что даёт быстрый и детерминированный вывод;
- Значительно крупнее по знаниям API-контрактов, чем 1–2B модели, но не требует GPU.

## Запуск

```bash
./up_ollama.sh
```

Скрипт идемпотентен и делает всё сам:

1. Поднимает Ollama в Docker-контейнере (порт 11434, volume `ollama:/root/.ollama`);
2. Скачивает модель `qwen3:4b`, если её ещё нет;
3. Генерирует 3 автотестов (2 контрактных + 1 функциональный) по [prompt.txt](prompt.txt) через API `/api/generate` (`num_ctx=16384`, `temperature=0.2`);
4. Пишет код в `tests/test_jsonplaceholder_api.py`, проверяет синтаксис;
5. Создаёт `.venv`, ставит `pytest` + `requests` и запускает тесты — по ТЗ все должны пройти.

## Тестируемый сервис

https://jsonplaceholder.typicode.com/ — публичный fake REST API (ресурсы posts, comments, albums, photos, todos, users).