"""Pydantic schema models for ReelStory Studio API, jobs, scripts, and render manifests."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Literal, Optional

from pydantic import BaseModel, Field

ChatTheme = Literal["imessage", "whatsapp", "instagram_dm"]
SpeakerSide = Literal["left", "right"]
CharacterGender = Literal["male", "female", "neutral"]
SfxCue = Optional[Literal["pop_in", "pop_out"]]
TTSProviderName = Literal[
    "elevenlabs_clone", "edge_free", "gemini_tts", "qwen3_local", "mock_ci"
]
JobMode = Literal["continue_reel", "create_story"]
JobStatus = Literal["queued", "running", "completed", "failed"]


# ---------------------------------------------------------------------------
# Core Data Contract: render_manifest.json
# ---------------------------------------------------------------------------


class CharacterSpec(BaseModel):
    id: str
    name: str
    gender: CharacterGender = "neutral"
    side: SpeakerSide = "left"
    voice_ref_path: Optional[str] = None


class MessageItem(BaseModel):
    id: int
    character_id: str
    side: SpeakerSide
    text: str
    audio_path: str
    start_sec: float = Field(ge=0.0)
    duration_sec: float = Field(gt=0.0)
    sfx: SfxCue = None


class RenderManifest(BaseModel):
    """Exact JSON contract shared between backend and Remotion 4 renderer."""

    job_id: str
    theme: ChatTheme = "imessage"
    chat_title: str
    fps: int = 60
    width: int = 1080
    height: int = 1920
    background_video_path: str
    background_start_sec: float = Field(default=0.0, ge=0.0)
    stitch_original_reel_path: Optional[str] = None
    total_duration_sec: float = Field(gt=0.0)
    characters: list[CharacterSpec]
    messages: list[MessageItem]


# ---------------------------------------------------------------------------
# LLM Structured Output Models
# ---------------------------------------------------------------------------


class ScriptCharacter(BaseModel):
    id: str = Field(description="Stable character id like char_1, char_2.")
    name: str = Field(description="Display name shown in chat.")
    gender: CharacterGender = Field(description="Speaker voice gender: male, female, or neutral.")
    side: SpeakerSide = Field(description="Bubble alignment: left or right.")
    speaker_label: Optional[str] = Field(
        default=None,
        description="Optional diarized speaker label from the Reel (e.g. spk_1, spk_2).",
    )


class ScriptLine(BaseModel):
    character_id: str = Field(description="Matches one of the character ids.")
    text: str = Field(description="Punchy chat message text (1-2 short sentences).")
    emotion: Optional[str] = Field(
        default=None,
        description="Brief delivery cue for TTS (e.g. 'shocked', 'whispering', 'sarcastic').",
    )


class StoryScript(BaseModel):
    chat_title: str = Field(description="Contact name or group chat title displayed in header.")
    characters: list[ScriptCharacter] = Field(min_length=1, max_length=12)
    lines: list[ScriptLine] = Field(min_length=1)


# ---------------------------------------------------------------------------
# Audio Diarization & Voice Extraction Models
# ---------------------------------------------------------------------------


class SpeakerSegment(BaseModel):
    speaker: str
    start_sec: float = Field(ge=0.0)
    end_sec: float = Field(gt=0.0)
    text: str = ""

    @property
    def duration_sec(self) -> float:
        return max(0.0, self.end_sec - self.start_sec)


class ExtractedSpeakerClip(BaseModel):
    speaker_label: str
    gender_hint: CharacterGender = "neutral"
    clip_path: str
    start_sec: float
    end_sec: float
    duration_sec: float


# ---------------------------------------------------------------------------
# API Request / Response Models
# ---------------------------------------------------------------------------


class CharacterInput(BaseModel):
    name: str = Field(min_length=1, max_length=40)
    gender: CharacterGender = "female"
    side: SpeakerSide = "left"
    voice_id: Optional[str] = None


class ContinueReelRequest(BaseModel):
    reel_url: str = Field(min_length=8, description="Instagram Reel, TikTok, or YouTube Short URL.")
    theme: ChatTheme = "imessage"
    tone: str = Field(default="dramatic", max_length=80)
    stitch_original_reel: bool = False
    tts_provider: Optional[TTSProviderName] = None
    extra_instructions: Optional[str] = Field(default=None, max_length=2000)
    message_count: Optional[int] = Field(default=None, ge=1)
    background_video: Optional[str] = None
    skip_render: bool = False


class CreateStoryRequest(BaseModel):
    prompt: str = Field(min_length=5, max_length=8000)
    characters: list[CharacterInput] = Field(
        default_factory=lambda: [
            CharacterInput(name="Maya", gender="female", side="left"),
            CharacterInput(name="Alex", gender="male", side="right"),
        ],
        min_length=1,
        max_length=12,
    )
    theme: ChatTheme = "imessage"
    tone: str = Field(default="dramatic", max_length=80)
    tts_provider: Optional[TTSProviderName] = None
    message_count: Optional[int] = Field(default=None, ge=1)
    background_video: Optional[str] = None
    skip_render: bool = False


class CreateFromScriptRequest(BaseModel):
    raw_script: str = Field(min_length=5, description="JSON or `Name: message` dialogue of unlimited length.")
    chat_title: Optional[str] = Field(default=None, max_length=80)
    characters: list[CharacterInput] = Field(default_factory=list, max_length=12)
    theme: ChatTheme = "imessage"
    tts_provider: Optional[TTSProviderName] = None
    background_video: Optional[str] = None
    skip_render: bool = False


class UpdateKeysRequest(BaseModel):
    gemini_api_key: Optional[str] = None
    elevenlabs_api_key: Optional[str] = None
    gemini_model: Optional[str] = None


class JobRecord(BaseModel):
    job_id: str
    mode: JobMode
    status: JobStatus = "queued"
    progress: int = Field(default=0, ge=0, le=100)
    stage: str = "Queued"
    title: Optional[str] = None
    theme: ChatTheme = "imessage"
    error: Optional[str] = None
    manifest_path: Optional[str] = None
    output_video_path: Optional[str] = None
    output_video_url: Optional[str] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())
    updated_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())


class ParkourUrlRequest(BaseModel):
    url: str = Field(min_length=8, description="YouTube, TikTok, or direct MP4 URL for a parkour background clip.")
    filename: Optional[str] = Field(default=None, max_length=80)


class HealthResponse(BaseModel):
    status: Literal["ok"] = "ok"
    app_env: str
    gemini_model: str
    mock_mode: bool
    parkour_clips: int
    available_tts_providers: list[str]
