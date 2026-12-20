"""Gemini Interactions API story generator for both Continue-a-Reel and Create-Story modes."""

from __future__ import annotations

import logging
import time
from pathlib import Path
from typing import Optional

from app.config import Settings
from app.models.schema import (
    CharacterInput,
    ExtractedSpeakerClip,
    ScriptCharacter,
    ScriptLine,
    StoryScript,
)

logger = logging.getLogger(__name__)


def _mock_reel_continuation_script(
    tone: str,
    speaker_clips: list[ExtractedSpeakerClip],
    message_count: Optional[int],
) -> StoryScript:
    spk1 = speaker_clips[0].speaker_label if speaker_clips else "spk_1"
    spk2 = speaker_clips[1].speaker_label if len(speaker_clips) > 1 else spk1

    characters = [
        ScriptCharacter(id="char_1", name="Maya", gender="female", side="left", speaker_label=spk1),
        ScriptCharacter(id="char_2", name="Alex", gender="male", side="right", speaker_label=spk2),
    ]
    template_lines = [
        ScriptLine(character_id="char_1", text="Wait... did you just see what happened at the end of that clip?", emotion=tone),
        ScriptLine(character_id="char_2", text="No way. Tell me you didn't actually open that door.", emotion=tone),
        ScriptLine(character_id="char_1", text="I didn't! The lock clicked from the INSIDE.", emotion="shocked"),
        ScriptLine(character_id="char_2", text="Leave the house right now. I'm pulling onto your street.", emotion="urgent"),
        ScriptLine(character_id="char_1", text="Hold on... someone just texted me from your number.", emotion="terrified"),
        ScriptLine(character_id="char_2", text="Maya, my phone is literally in my hand on the dashboard.", emotion="shocked"),
    ]
    target = message_count or len(template_lines)
    selected = [template_lines[i % len(template_lines)] for i in range(max(1, target))]
    return StoryScript(chat_title="Maya", characters=characters, lines=selected)


def _mock_prompt_story_script(
    prompt: str,
    characters_in: list[CharacterInput],
    tone: str,
    message_count: Optional[int],
) -> StoryScript:
    chars: list[ScriptCharacter] = []
    for idx, c in enumerate(characters_in):
        chars.append(
            ScriptCharacter(
                id=f"char_{idx + 1}",
                name=c.name,
                gender=c.gender,
                side=c.side,
            )
        )
    if len(chars) == 1:
        chars.append(ScriptCharacter(id="char_2", name="Sam", gender="male", side="right"))

    snippet = prompt.strip()[:80]
    sample_texts = [
        f"Okay, please tell me you're joking about this: {snippet}",
        "I wish I were joking. Check the photo I'm about to send.",
        "Wait a second... how long has that been sitting there?!",
        "Since Tuesday. And nobody in the group chat noticed.",
        "Do NOT tell anyone else until we get the full story.",
        "Too late. They already know we found out.",
    ]
    lines: list[ScriptLine] = []
    count = max(1, message_count or len(sample_texts))
    for i in range(count):
        char = chars[i % len(chars)]
        lines.append(ScriptLine(character_id=char.id, text=sample_texts[i % len(sample_texts)], emotion=tone))

    left_char = next((c for c in chars if c.side == "left"), chars[0])
    chat_title = left_char.name if len(chars) <= 2 else f"{left_char.name} & {len(chars) - 1} others"
    return StoryScript(chat_title=chat_title, characters=chars, lines=lines)


def _wait_for_file_active(client: object, uploaded_file: object, timeout_sec: float = 120.0) -> object:
    deadline = time.monotonic() + timeout_sec
    current = uploaded_file
    while True:
        state = getattr(current, "state", None)
        state_name = getattr(state, "name", str(state or "")).upper()
        if state_name == "ACTIVE":
            return current
        if state_name == "FAILED":
            raise RuntimeError("Gemini Files API failed to process uploaded Reel video.")
        if time.monotonic() > deadline:
            raise TimeoutError("Timed out waiting for Gemini Files API to process Reel video.")
        time.sleep(2.0)
        current = client.files.get(name=getattr(current, "name"))


def generate_reel_continuation(
    *,
    video_path: Path,
    speaker_clips: list[ExtractedSpeakerClip],
    tone: str,
    message_count: Optional[int],
    extra_instructions: Optional[str],
    settings: Settings,
    platform: str = "instagram",
) -> StoryScript:
    """Watch the downloaded short video (Instagram Reel / TikTok / YouTube Short) and write a chat continuation."""
    if settings.mock_mode:
        return _mock_reel_continuation_script(tone, speaker_clips, message_count)

    if not settings.gemini_api_key:
        raise RuntimeError(
            "GEMINI_API_KEY is not set. Add it in Settings -> API Keys (or paste a custom script in Create Story)."
        )

    from google import genai

    client = genai.Client(api_key=settings.gemini_api_key)
    uploaded = client.files.upload(file=str(video_path))
    try:
        uploaded = _wait_for_file_active(client, uploaded)
        speaker_summary = ", ".join(
            f"{c.speaker_label} ({c.gender_hint}, {c.duration_sec:.1f}s sample)"
            for c in speaker_clips
        ) or "spk_1 (single speaker)"
        platform_label = {
            "instagram": "Instagram Reel",
            "tiktok": "TikTok video",
            "youtube_shorts": "YouTube Short",
        }.get(platform, "short video")
        length_rule = (
            f"of approximately {message_count} short messages"
            if message_count
            else "using as many messages as needed to tell the full, complete, satisfying story with no artificial cutoff"
        )

        prompt_text = (
            f"Watch this {platform_label} carefully — every spoken line, visual reveal, and emotional beat. "
            f"Write a gripping, natural {tone} continuation formatted as a rapid-fire smartphone text message conversation "
            f"{length_rule}.\n"
            f"Detected speaker reference clips from the video: {speaker_summary}.\n"
            "Rules:\n"
            "1. Map each character to a speaker_label (e.g. spk_1, spk_2) matching the video's voices.\n"
            "2. Keep each message punchy (5-20 words) so TTS voiceover pacing feels snappy.\n"
            "3. Assign the primary responder to side='left' and the POV protagonist to side='right'.\n"
            "4. End on a killer twist, punchline, or cliffhanger.\n"
        )
        if extra_instructions:
            prompt_text += f"Additional user direction: {extra_instructions}\n"

        interaction = client.interactions.create(
            model=settings.gemini_model,
            input=[
                {
                    "type": "video",
                    "uri": uploaded.uri,
                    "mime_type": uploaded.mime_type or "video/mp4",
                },
                {"type": "text", "text": prompt_text},
            ],
            response_format={
                "type": "text",
                "mime_type": "application/json",
                "schema": StoryScript.model_json_schema(),
            },
        )
        if not interaction.output_text:
            raise RuntimeError("Gemini Interactions API returned empty output_text for Reel continuation.")
        return StoryScript.model_validate_json(interaction.output_text)
    finally:
        try:
            client.files.delete(name=uploaded.name)
        except Exception:
            pass


def generate_story_from_prompt(
    *,
    prompt: str,
    characters: list[CharacterInput],
    tone: str,
    message_count: Optional[int],
    settings: Settings,
) -> StoryScript:
    """Generate a structured multi-turn chat story from a text prompt using Gemini Interactions API."""
    if settings.mock_mode:
        return _mock_prompt_story_script(prompt, characters, tone, message_count)

    if not settings.gemini_api_key:
        raise RuntimeError(
            "GEMINI_API_KEY is not set. Add it in Settings -> API Keys, or use 'Bring Your Own AI / Custom Script' mode for free without an API key."
        )

    from google import genai

    client = genai.Client(api_key=settings.gemini_api_key)
    char_lines = "\n".join(
        f"- id=char_{i + 1}, name={c.name}, gender={c.gender}, side={c.side}"
        for i, c in enumerate(characters)
    )
    length_rule = (
        f"of approximately {message_count} messages"
        if message_count
        else "with as many messages as needed to tell the full, complete story naturally (no message limit)"
    )
    user_input = (
        f"Write a {tone} viral short-form text message story {length_rule} based on this premise:\n"
        f"{prompt}\n\n"
        f"Use these exact characters:\n{char_lines}\n\n"
        "Rules:\n"
        "1. Keep every message natural, readable, and spoken-friendly (no markdown or stage directions inside text).\n"
        "2. Each message should be 5-22 words for crisp vertical video pacing.\n"
        "3. Build tension or comedy quickly and land a memorable ending."
    )

    interaction = client.interactions.create(
        model=settings.gemini_model,
        input=user_input,
        response_format={
            "type": "text",
            "mime_type": "application/json",
            "schema": StoryScript.model_json_schema(),
        },
    )
    if not interaction.output_text:
        raise RuntimeError("Gemini Interactions API returned empty output_text for story prompt.")
    return StoryScript.model_validate_json(interaction.output_text)
