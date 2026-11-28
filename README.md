# claude-code-ru-setup

> **English summary:** 1-command setup for **Claude Code** in Russia & CIS without VPN using AggreGate AI's native Anthropic Messages API (`POST /v1/messages` — no `claude-code-router` needed). Includes idempotent macOS/Linux (`setup.sh`) and Windows PowerShell (`setup.ps1`) scripts with `--dry-run` and `direct|cf` gateway switching, plus ready-to-import templates for **n8n** and an async streaming **Telegram bot (`aiogram 3`)**.

Настройка **Claude Code** в России и СНГ за 30 секунд **без VPN** и без сторонних роутеров (`claude-code-router` не нужен): используется нативный эндпоинт `POST /v1/messages` через [AggreGate AI](https://aggregate.surf/register?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup).

В репозитории также лежат готовые шаблоны:
- Воркфлоу для **n8n** ([`templates/n8n-ai-assistant-workflow.json`](templates/n8n-ai-assistant-workflow.json))
- Асинхронный **Telegram-бот на `aiogram 3`** со стримингом и `/model` ([`templates/telegram-bot-aiogram3/`](templates/telegram-bot-aiogram3/))

---

## 1. Запуск Claude Code за 30 секунд (без VPN)

### Что понадобится
1. Установленный Claude Code CLI (`npm install -g @anthropic-ai/claude-code`).
2. API-ключ `sk-ag-...` из [личного кабинета AggreGate AI](https://aggregate.surf/register?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup) (минимальное пополнение от `$1` / ~`83 ₽` через СБП, карты РФ МИР или USDT/TON/BTC; без подписки, остаток баланса не сгорает).

### macOS / Linux (`setup.sh`)

```bash
git clone https://github.com/aggregate-surf/claude-code-ru-setup.git
cd claude-code-ru-setup

# Сначала можно проверить без изменения ~/.bashrc / ~/.zshrc:
bash setup.sh --dry-run --key sk-ag-ваш-ключ

# Применить настройку (идемпотентно — повторный запуск не дублирует блок):
bash setup.sh --key sk-ag-ваш-ключ
```

Скрипт `setup.sh`:
- проверяет доступность `https://api.aggregate.surf/v1/models/status` без VPN;
- проверяет наличие `claude` CLI в `PATH`;
- аккуратно добавляет или обновляет блок `# >>> aggregate-claude-code >>>` в `~/.bashrc` или `~/.zshrc`.

Полезные флаги `setup.sh`:
- `--gateway direct` (по умолчанию) → `https://api.aggregate.surf` (прямой маршрут, быстрее всего из РФ без VPN);
- `--gateway cf` → `https://gw.aggregate.surf` (Cloudflare-шлюз, если вы за VPN или на зарубежном VPS);
- `--shell bash|zsh` → явный выбор профиля (`~/.bashrc` или `~/.zshrc`);
- `--dry-run` → сухой прогон без записи на диск;
- `--uninstall` → чистое удаление управляемого блока из профиля.

### Windows PowerShell (`setup.ps1`)

```powershell
# Предпросмотр без записи переменных окружения:
.\setup.ps1 -DryRun -Key "sk-ag-ваш-ключ"

# Сохранение переменных в User Environment ([Environment]::SetEnvironmentVariable):
.\setup.ps1 -Key "sk-ag-ваш-ключ"

# Через Cloudflare-шлюз (если используете VPN):
.\setup.ps1 -Gateway cf -Key "sk-ag-ваш-ключ"
```

### Ручная настройка (2 переменные окружения)

Если предпочитаете прописать вручную — важно указывать `ANTHROPIC_BASE_URL` **без суффикса `/v1`**, так как Claude Code сам добавляет `/v1/messages`:

```bash
export ANTHROPIC_BASE_URL="https://api.aggregate.surf"
export ANTHROPIC_AUTH_TOKEN="sk-ag-ваш-ключ"
claude
```

Подробная документация по Claude Code: [aggregate.surf/docs/integrations/claude-code](https://aggregate.surf/docs/integrations/claude-code?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup).

---

## Актуальные тарифы в рублях (28.11.2026)

Курс ЦБ РФ: **`1 USD = 82.27 ₽`**. Оплата по факту без подписки, автоматический prompt caching до `−90%` на стандартных ID моделей. Помимо `/v1/messages` и `/v1/chat/completions` доступны `/v1/responses`, `/v1/embeddings`, генерация фото и видео.

| Модель (`model_id`) | Вход / 1M | Выход / 1M | Кэш чтения / 1M |
| :--- | ---: | ---: | ---: |
| `deepseek-v4.1-flash` | `1,40 ₽` (`$0.017`) | `4,20 ₽` (`$0.051`) | `0,14 ₽` (`$0.0017`) |
| `claude-sonnet-4.6` | `34,6 ₽` (`$0.42`) | `172,8 ₽` (`$2.10`) | `3,5 ₽` (`$0.042`) |
| `claude-opus-5.5` | `133,7 ₽` (`$1.625`) | `454,6 ₽` (`$5.525`) | `13,4 ₽` (`$0.1625`) |
| `claude-haiku-4.5` | `11,5 ₽` (`$0.14`) | `57,6 ₽` (`$0.70`) | — |
| `gpt-6-luna` | `10,7 ₽` (`$0.13`) | `64,2 ₽` (`$0.78`) | — |
| `gpt-6.1-sol` | `53,5 ₽` (`$0.65`) | `320,9 ₽` (`$3.90`) | — |
| `gpt-6.2-astra` | `85,6 ₽` (`$1.04`) | `427,8 ₽` (`$5.20`) | — |
| `gemini-3.1-pro-preview` | `23,0 ₽` (`$0.28`) | `138,2 ₽` (`$1.68`) | — |

Живой прайс и сравнение с конкурентами в РФ: [aggregate.surf/pricing/compare](https://aggregate.surf/pricing/compare?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup) · Статус и TTFT моделей: [aggregate.surf/status](https://aggregate.surf/status?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup).

---

## 2. Шаблон воркфлоу для n8n

Готовый JSON: [`templates/n8n-ai-assistant-workflow.json`](templates/n8n-ai-assistant-workflow.json).

Воркфлоу содержит:
- **Webhook Trigger** (`POST /ai-assistant`) + опциональный **Telegram Trigger** (выключен по умолчанию);
- **AI Agent** + **OpenAI Chat Model** с `baseURL: https://api.aggregate.surf/v1` и моделью `deepseek-v4.1-flash` по умолчанию (переключается полем `model` в теле запроса, например на `claude-sonnet-4.6`);
- альтернативный узел **HTTP Request** с прямым вызовом `POST /v1/chat/completions` на `claude-sonnet-4.6`;
- **Respond to Webhook** и опциональный **Reply via Telegram**.

### Импорт в n8n
1. Откройте n8n → **Workflows → Import from File** и выберите `templates/n8n-ai-assistant-workflow.json`.
2. Создайте Credential типа **OpenAI** (`Credentials → Add Credential → OpenAI`):
   - **API Key:** `sk-ag-...`
   - **Base URL:** `https://api.aggregate.surf/v1` (для серверов за пределами РФ/через VPN — `https://gw.aggregate.surf/v1`)
   - **Organization ID:** оставьте пустым
3. Привяжите созданный Credential в узле **OpenAI Chat Model (AggreGate AI)** и активируйте воркфлоу.

Пример вызова Webhook:

```bash
curl -X POST https://your-n8n-host/webhook/ai-assistant \
  -H "Content-Type: application/json" \
  -d '{"prompt": "Сделай краткое ревью Dockerfile", "model": "claude-sonnet-4.6"}'
```

---

## 3. Шаблон Telegram-бота на `aiogram 3` + `AsyncOpenAI`

Каталог: [`templates/telegram-bot-aiogram3/`](templates/telegram-bot-aiogram3/).

Возможности:
- асинхронный стриминг ответов с защитой от `FloodWait` (обновление текста раз в ~1.2 с) и разбиением длинных ответов (>4000 символов);
- выбор модели на лету через команду `/model` (инлайн-кнопки с подсказками цен в `₽` или `/model claude-sonnet-4.6`);
- память диалога на пользователя (`/clear` для сброса) с автоматическим prompt caching.

### Запуск бота

```bash
cd templates/telegram-bot-aiogram3
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

cp .env.example .env
# Впишите BOT_TOKEN (от @BotFather) и AGGREGATE_API_KEY (sk-ag-...) в .env

python3 bot.py
```

---

## Частые вопросы

- **Почему в `ANTHROPIC_BASE_URL` нет `/v1`, а в n8n / Telegram-боте есть `/v1`?**  
  Claude Code сам добавляет путь `/v1/messages` к `ANTHROPIC_BASE_URL`. Клиенты OpenAI SDK (`AsyncOpenAI`, n8n OpenAI Chat Model) ожидают базовый префикс `https://api.aggregate.surf/v1`.
- **Не открывается `api.aggregate.surf` из-за включённого VPN / зарубежного сервера?**  
  Используйте Cloudflare-шлюз: `--gateway cf` (`https://gw.aggregate.surf` для Claude Code, `https://gw.aggregate.surf/v1` для OpenAI SDK / n8n).
- **Как проверить состояние моделей до запуска?**  
  Выполните `curl https://api.aggregate.surf/v1/models/status` или откройте [aggregate.surf/status](https://aggregate.surf/status?utm_source=github&utm_medium=oss&utm_campaign=claude_code_ru_setup).

---

## Лицензия

[MIT](LICENSE)
