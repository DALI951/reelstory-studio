"""Custom AI script parser and master prompt generator for ReelStory Studio.

Allows users to copy a ready-made prompt into ANY AI (ChatGPT, Gemini, Claude, etc.)
and paste the resulting JSON or `Speaker: message` dialogue of unlimited length back
into ReelStory Studio with zero Gemini API key required.
"""

from __future__ import annotations

import json
import re
from typing import Any, Optional

from app.models.schema import (
    CharacterGender,
    CharacterInput,
    ScriptCharacter,
    ScriptLine,
    SpeakerSide,
    StoryScript,
)

_CODE_FENCE_RE = re.compile(r"```(?:json|text|markdown)?\s*(.*?)```", re.DOTALL | re.IGNORECASE)
_DIALOGUE_LINE_RE = re.compile(r"^\s*(?:\*\*)?([A-Za-z0-9 _'.-]{1,32})(?:\*\*)?\s*:\s*(.+?)\s*$")


def build_master_ai_prompt(
    *,
    topic: str = "",
    tone: str = "dramatic",
    characters: list[CharacterInput] | None = None,
) -> str:
    """Return a copy-pasteable master prompt that teaches any AI the exact ReelStory format."""
    cast = characters or [
        CharacterInput(name="Maya", gender="female", side="left"),
        CharacterInput(name="Alex", gender="male", side="right"),
    ]
    cast_json = json.dumps(
        [
            {
                "id": f"char_{i + 1}",
                "name": c.name,
                "gender": c.gender,
                "side": c.side,
            }
            for i, c in enumerate(cast)
        ],
        indent=2,
    )
    topic_block = (
        f"Story premise: {topic.strip()}\n"
        if topic.strip()
        else "Story premise: [REPLACE THIS WITH YOUR STORY IDEA]\n"
    )
    return (
        "You are writing a viral vertical 9:16 text-message chat story for ReelStory Studio.\n"
        f"{topic_block}"
        f"Tone: {tone}\n\n"
        "IMPORTANT FORMAT RULES:\n"
        "1. Return ONLY valid JSON matching the exact schema below (no extra commentary).\n"
        "2. There is NO message limit — write as many messages as needed to tell a complete, "
        "gripping story with natural back-and-forth pacing, escalation, and a killer ending.\n"
        "3. Keep each message natural and punchy (4-22 words) so text-to-speech voiceover sounds crisp.\n"
        "4. Do NOT put stage directions, asterisks, or emojis that sound awkward when read aloud.\n"
        "5. Use `side: \"left\"` for the other person(s) and `side: \"right\"` for the POV protagonist.\n\n"
        "EXACT JSON SCHEMA TO OUTPUT:\n"
        "{\n"
        f'  "chat_title": "{cast[0].name}",\n'
        f'  "characters": {cast_json},\n'
        '  "lines": [\n'
        '    {"character_id": "char_1", "text": "Wait... did you just hear that upstairs?", "emotion": "nervous"},\n'
        '    {"character_id": "char_2", "text": "I am literally 20 minutes away. Nobody should be home.", "emotion": "shocked"}\n'
        "  ]\n"
        "}\n"
    )


def _extract_json_candidate(raw: str) -> str:
    text = raw.strip()
    fence = _CODE_FENCE_RE.search(text)
    if fence:
        text = fence.group(1).strip()
    return text


def _normalize_gender(value: Any, fallback_index: int) -> CharacterGender:
    val = str(value or "").strip().lower()
    if val in {"male", "female", "neutral"}:
        return val  # type: ignore[return-value]
    return "female" if fallback_index % 2 == 0 else "male"


def _normalize_side(value: Any, fallback_index: int) -> SpeakerSide:
    val = str(value or "").strip().lower()
    if val in {"left", "right"}:
        return val  # type: ignore[return-value]
    return "left" if fallback_index % 2 == 0 else "right"


def parse_custom_script(
    raw_script: str,
    *,
    fallback_characters: list[CharacterInput] | None = None,
    chat_title_override: Optional[str] = None,
) -> StoryScript:
    """Parse either structured ReelStory JSON or plain `Name: message` dialogue of unlimited length."""
    cleaned = (raw_script or "").strip()
    if not cleaned:
        raise ValueError("Custom script is empty. Paste JSON or `Name: message` dialogue lines.")

    # 1. Try JSON parsing first
    json_candidate = _extract_json_candidate(cleaned)
    if json_candidate.startswith("{") or json_candidate.startswith("["):
        try:
            parsed = json.loads(json_candidate)
            return _script_from_json_object(
                parsed,
                fallback_characters=fallback_characters,
                chat_title_override=chat_title_override,
            )
        except Exception:
            # Fall through to dialogue parser if it wasn't valid JSON
            pass

    # 2. Plain `Name: message` screenplay parser
    return _script_from_dialogue_lines(
        cleaned,
        fallback_characters=fallback_characters,
        chat_title_override=chat_title_override,
    )


def _script_from_json_object(
    data: Any,
    *,
    fallback_characters: list[CharacterInput] | None,
    chat_title_override: Optional[str],
) -> StoryScript:
    # Exact StoryScript JSON
    if isinstance(data, dict) and "characters" in data and "lines" in data:
        script = StoryScript.model_validate(data)
        if chat_title_override and chat_title_override.strip():
            script.chat_title = chat_title_override.strip()
        return script

    # Flexible dict (`messages` or `lines` with `speaker`/`name` + `text`) or plain JSON list
    raw_items: list[dict[str, Any]] = []
    title = chat_title_override or ""
    if isinstance(data, list):
        raw_items = [item for item in data if isinstance(item, dict)]
    elif isinstance(data, dict):
        title = title or str(data.get("chat_title") or data.get("title") or "").strip()
        items = data.get("messages") or data.get("lines") or []
        raw_items = [item for item in items if isinstance(item, dict)]

    if not raw_items:
        raise ValueError("JSON did not contain any valid `lines` or `messages` items.")

    dialogue_rows: list[tuple[str, str, Optional[str]]] = []
    for item in raw_items:
        speaker = str(
            item.get("speaker")
            or item.get("name")
            or item.get("character")
            or item.get("character_id")
            or "Speaker"
        ).strip()
        text = str(item.get("text") or item.get("message") or item.get("content") or "").strip()
        emotion = str(item.get("emotion") or "").strip() or None
        if text:
            dialogue_rows.append((speaker, text, emotion))

    return _build_script_from_rows(
        dialogue_rows,
        fallback_characters=fallback_characters,
        chat_title_override=title or None,
    )


def _script_from_dialogue_lines(
    raw_text: str,
    *,
    fallback_characters: list[CharacterInput] | None,
    chat_title_override: Optional[str],
) -> StoryScript:
    rows: list[tuple[str, str, Optional[str]]] = []
    default_cast = fallback_characters or [
        CharacterInput(name="Maya", gender="female", side="left"),
        CharacterInput(name="Alex", gender="male", side="right"),
    ]
    unnamed_index = 0

    for line in raw_text.splitlines():
        stripped = line.strip()
        if not stripped:
            continue
        match = _DIALOGUE_LINE_RE.match(stripped)
        if match:
            speaker = match.group(1).strip()
            text = match.group(2).strip()
            if text:
                rows.append((speaker, text, None))
        else:
            # Alternate between fallback characters if user pasted plain lines without names
            speaker = default_cast[unnamed_index % len(default_cast)].name
            unnamed_index += 1
            rows.append((speaker, stripped, None))

    if not rows:
        raise ValueError("Could not parse any messages from the pasted script.")

    return _build_script_from_rows(
        rows,
        fallback_characters=fallback_characters,
        chat_title_override=chat_title_override,
    )


def _build_script_from_rows(
    rows: list[tuple[str, str, Optional[str]]],
    *,
    fallback_characters: list[CharacterInput] | None,
    chat_title_override: Optional[str],
) -> StoryScript:
    hint_by_name = {
        c.name.strip().lower(): c for c in (fallback_characters or []) if c.name.strip()
    }
    char_by_key: dict[str, ScriptCharacter] = {}
    ordered_chars: list[ScriptCharacter] = []
    lines: list[ScriptLine] = []

    for speaker_name, text, emotion in rows:
        key = speaker_name.strip().lower()
        if key not in char_by_key:
            idx = len(ordered_chars)
            hint = hint_by_name.get(key)
            char = ScriptCharacter(
                id=f"char_{idx + 1}",
                name=hint.name if hint else speaker_name.strip(),
                gender=hint.gender if hint else _normalize_gender(None, idx),
                side=hint.side if hint else _normalize_side(None, idx),
            )
            char_by_key[key] = char
            ordered_chars.append(char)

        lines.append(
            ScriptLine(
                character_id=char_by_key[key].id,
                text=text,
                emotion=emotion,
            )
        )

    left_char = next((c for c in ordered_chars if c.side == "left"), ordered_chars[0])
    default_title = (
        left_char.name
        if len(ordered_chars) <= 2
        else f"{left_char.name} & {len(ordered_chars) - 1} others"
    )
    return StoryScript(
        chat_title=(chat_title_override or default_title).strip() or "Chat",
        characters=ordered_chars,
        lines=lines,
    )
