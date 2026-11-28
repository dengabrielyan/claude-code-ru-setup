#!/usr/bin/env python3
"""Async Telegram AI assistant bot built with aiogram 3 + AsyncOpenAI (AggreGate AI).

Features:
  - Direct connection from Russia/CIS without VPN (https://api.aggregate.surf/v1)
  - Real streaming responses with rate-limited Telegram message updates
  - Per-user model switching via /model (inline buttons or /model <model_id>)
  - Bounded per-user conversation memory (benefits from automatic prompt caching)
"""
from __future__ import annotations

import asyncio
import logging
import os
import time
from collections import defaultdict, deque
from dataclasses import dataclass

try:
    from dotenv import load_dotenv

    load_dotenv()
except ImportError:
    pass

from aiogram import Bot, Dispatcher, F, types
from aiogram.exceptions import TelegramBadRequest, TelegramRetryAfter
from aiogram.filters import Command, CommandObject, CommandStart
from aiogram.types import CallbackQuery, InlineKeyboardButton, InlineKeyboardMarkup
from openai import (
    APIError,
    APITimeoutError,
    AsyncOpenAI,
    AuthenticationError,
    RateLimitError,
)


@dataclass(frozen=True)
class ModelOption:
    model_id: str
    label: str
    rub_hint: str


AVAILABLE_MODELS: tuple[ModelOption, ...] = (
    ModelOption("deepseek-v4.1-flash", "DeepSeek V4.1 Flash", "1,40 / 4,20 ₽ за 1M"),
    ModelOption("claude-sonnet-4.6", "Claude Sonnet 4.6", "34,6 / 172,8 ₽ за 1M"),
    ModelOption("claude-opus-5.5", "Claude Opus 5.5", "133,7 / 454,6 ₽ за 1M"),
    ModelOption("claude-haiku-4.5", "Claude Haiku 4.5", "11,5 / 57,6 ₽ за 1M"),
    ModelOption("gpt-6-luna", "GPT-6 Luna", "10,7 / 64,2 ₽ за 1M"),
    ModelOption("gpt-6.1-sol", "GPT-6.1 Sol", "53,5 / 320,9 ₽ за 1M"),
    ModelOption("gpt-6.2-astra", "GPT-6.2 Astra", "85,6 / 427,8 ₽ за 1M"),
    ModelOption("gemini-3.1-pro-preview", "Gemini 3.1 Pro", "23,0 / 138,2 ₽ за 1M"),
)

DEFAULT_BASE_URL = "https://api.aggregate.surf/v1"
DEFAULT_MODEL = os.getenv("AGGREGATE_DEFAULT_MODEL", "deepseek-v4.1-flash")
SYSTEM_PROMPT = os.getenv(
    "SYSTEM_PROMPT",
    "Ты полезный ИИ-ассистент в Telegram. Отвечай структурированно, кратко и на языке пользователя.",
)
MAX_HISTORY_MESSAGES = max(2, int(os.getenv("MAX_HISTORY_MESSAGES", "16")))
STREAM_EDIT_INTERVAL = max(0.5, float(os.getenv("STREAM_EDIT_INTERVAL", "1.2")))
MAX_TOKENS = max(64, int(os.getenv("AGGREGATE_MAX_TOKENS", "2000")))
TELEGRAM_MSG_LIMIT = 4000

# In-memory per-user state (swap for Redis/SQLite in multi-worker production)
user_models: dict[int, str] = defaultdict(lambda: DEFAULT_MODEL)
user_history: dict[int, deque[dict[str, str]]] = defaultdict(
    lambda: deque(maxlen=MAX_HISTORY_MESSAGES)
)

dp = Dispatcher()
ai_client: AsyncOpenAI | None = None


def get_ai_client() -> AsyncOpenAI:
    global ai_client
    if ai_client is None:
        api_key = os.environ["AGGREGATE_API_KEY"]
        base_url = os.getenv("AGGREGATE_BASE_URL", DEFAULT_BASE_URL).rstrip("/")
        ai_client = AsyncOpenAI(
            api_key=api_key,
            base_url=base_url,
            timeout=90.0,
        )
    return ai_client


def split_chunks(text: str, limit: int = TELEGRAM_MSG_LIMIT) -> list[str]:
    clean = text.strip()
    if not clean:
        return ["Модель вернула пустой ответ."]
    return [clean[i : i + limit] for i in range(0, len(clean), limit)]


def build_model_keyboard(active_model: str) -> InlineKeyboardMarkup:
    rows: list[list[InlineKeyboardButton]] = []
    for opt in AVAILABLE_MODELS:
        prefix = "✓ " if opt.model_id == active_model else ""
        rows.append(
            [
                InlineKeyboardButton(
                    text=f"{prefix}{opt.label} ({opt.rub_hint})",
                    callback_data=f"model:{opt.model_id}",
                )
            ]
        )
    return InlineKeyboardMarkup(inline_keyboard=rows)


@dp.message(CommandStart())
async def cmd_start(message: types.Message) -> None:
    if message.from_user:
        user_history[message.from_user.id].clear()
        current_model = user_models[message.from_user.id]
    else:
        current_model = DEFAULT_MODEL

    await message.answer(
        "Привет! Я ИИ-ассистент на базе AggreGate AI.\n\n"
        f"Текущая модель: `{current_model}`\n"
        "Команды:\n"
        "• /model — выбрать модель (DeepSeek, Claude, GPT, Gemini)\n"
        "• /clear — сбросить историю диалога\n"
        "• /help — справка\n\n"
        "Напиши любой вопрос — ответ придёт в режиме стриминга.",
    )


@dp.message(Command("help"))
async def cmd_help(message: types.Message) -> None:
    uid = message.from_user.id if message.from_user else 0
    current_model = user_models[uid]
    await message.answer(
        f"Активная модель: {current_model}\n"
        "• /model — открыть меню выбора модели\n"
        "• /model claude-sonnet-4.6 — переключить модель напрямую по ID\n"
        "• /clear — очистить контекст диалога"
    )


@dp.message(Command("clear"))
async def cmd_clear(message: types.Message) -> None:
    if message.from_user:
        user_history[message.from_user.id].clear()
    await message.answer("История диалога очищена.")


@dp.message(Command("model"))
async def cmd_model(message: types.Message, command: CommandObject) -> None:
    if not message.from_user:
        return
    uid = message.from_user.id
    arg = (command.args or "").strip()
    if arg:
        user_models[uid] = arg
        await message.answer(f"Модель переключена на: {arg}")
        return

    current = user_models[uid]
    await message.answer(
        f"Текущая модель: {current}\nВыберите модель (цены за 1M вход / выход):",
        reply_markup=build_model_keyboard(current),
    )


@dp.callback_query(F.data.startswith("model:"))
async def on_model_select(callback: CallbackQuery) -> None:
    if not callback.from_user or not callback.data:
        return
    chosen = callback.data.split(":", 1)[1].strip()
    if not chosen:
        await callback.answer("Некорректный ID модели.", show_alert=True)
        return

    uid = callback.from_user.id
    user_models[uid] = chosen
    if callback.message:
        try:
            await callback.message.edit_text(
                f"Текущая модель: {chosen}\nВыберите модель (цены за 1M вход / выход):",
                reply_markup=build_model_keyboard(chosen),
            )
        except TelegramBadRequest:
            pass
    await callback.answer(f"Выбрана модель: {chosen}")


async def _safe_edit(msg: types.Message, text: str) -> bool:
    try:
        await msg.edit_text(text)
        return True
    except TelegramRetryAfter as exc:
        await asyncio.sleep(float(exc.retry_after))
        return False
    except TelegramBadRequest:
        return False


@dp.message(F.text)
async def on_text(message: types.Message) -> None:
    if not message.from_user or not message.text:
        return

    uid = message.from_user.id
    model_id = user_models[uid]
    history = user_history[uid]
    messages: list[dict[str, str]] = [
        {"role": "system", "content": SYSTEM_PROMPT},
        *history,
        {"role": "user", "content": message.text},
    ]

    draft = await message.answer(f"[{model_id}] Думаю…")
    buf: list[str] = []
    last_edit = 0.0
    last_sent = ""

    try:
        client = get_ai_client()
        stream = await client.chat.completions.create(
            model=model_id,
            messages=messages,  # type: ignore[arg-type]
            max_tokens=MAX_TOKENS,
            stream=True,
        )

        async for chunk in stream:
            if not chunk.choices:
                continue
            delta = chunk.choices[0].delta.content
            if not delta:
                continue
            buf.append(delta)

            now = time.monotonic()
            preview = "".join(buf)[:TELEGRAM_MSG_LIMIT]
            if now - last_edit >= STREAM_EDIT_INTERVAL and preview != last_sent:
                if await _safe_edit(draft, preview + " ▍"):
                    last_sent = preview
                    last_edit = now

        full_reply = "".join(buf).strip()
        parts = split_chunks(full_reply)

        if parts[0] != last_sent:
            await _safe_edit(draft, parts[0])
        for extra_part in parts[1:]:
            await message.answer(extra_part)

        if full_reply:
            history.append({"role": "user", "content": message.text})
            history.append({"role": "assistant", "content": full_reply})

    except AuthenticationError:
        await _safe_edit(
            draft,
            "Ошибка авторизации API: проверьте AGGREGATE_API_KEY в .env.",
        )
    except RateLimitError:
        await _safe_edit(
            draft,
            "Превышен лимит запросов (429). Попробуйте повторить через пару секунд.",
        )
    except APITimeoutError:
        await _safe_edit(
            draft,
            "Таймаут ответа модели. Попробуйте повторить или переключиться на более быструю модель (/model).",
        )
    except APIError as exc:
        logging.exception("AggreGate API error for model=%s: %s", model_id, exc)
        await _safe_edit(
            draft,
            "Временная ошибка ИИ-сервиса. Попробуйте повторить запрос позже.",
        )


async def main() -> None:
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s %(levelname)s %(name)s: %(message)s",
    )
    bot_token = os.environ.get("BOT_TOKEN", "").strip()
    api_key = os.environ.get("AGGREGATE_API_KEY", "").strip()
    if not bot_token or not api_key:
        raise RuntimeError(
            "Both BOT_TOKEN and AGGREGATE_API_KEY must be set (see .env.example)."
        )

    bot = Bot(token=bot_token)
    client = get_ai_client()
    try:
        logging.info(
            "Starting Telegram bot (default model=%s, base_url=%s)",
            DEFAULT_MODEL,
            os.getenv("AGGREGATE_BASE_URL", DEFAULT_BASE_URL),
        )
        await dp.start_polling(bot)
    finally:
        await client.close()
        await bot.session.close()


if __name__ == "__main__":
    asyncio.run(main())
