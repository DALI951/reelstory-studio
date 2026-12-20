"""Async background job queue orchestrating Continue-a-Reel and Create-Story pipelines."""

from __future__ import annotations

import asyncio
import logging
import uuid
from pathlib import Path
from typing import Optional

from app.config import Settings
from app.db import JobStore
from app.models.schema import (
    CharacterSpec,
    ContinueReelRequest,
    CreateFromScriptRequest,
    CreateStoryRequest,
    ExtractedSpeakerClip,
    JobRecord,
    StoryScript,
    TTSProviderName,
)
from app.services.audio_pipeline import extract_speaker_voice_clips
from app.services.parkour_fetcher import generate_starter_parkour_clip
from app.services.reel_ingest import download_reel
from app.services.render_runner import render_video_from_manifest
from app.services.script_parser import parse_custom_script
from app.services.story_llm import generate_reel_continuation, generate_story_from_prompt
from app.services.timeline_builder import SynthesizedLine, build_render_manifest
from app.services.tts import get_tts_provider

logger = logging.getLogger(__name__)


class JobQueueManager:
    """Manages async background jobs and updates SQLite stage progress 0-100%."""

    def __init__(self, settings: Settings, store: JobStore) -> None:
        self.settings = settings
        self.store = store
        self._tasks: dict[str, asyncio.Task[None]] = {}

    def submit_continue_reel(self, request: ContinueReelRequest) -> JobRecord:
        job_id = f"job_{uuid.uuid4().hex[:10]}"
        record = self.store.create_job(
            job_id=job_id,
            mode="continue_reel",
            theme=request.theme,
            request_payload=request.model_dump(mode="json"),
            title="Continuing Reel...",
        )
        task = asyncio.create_task(self._run_continue_reel(job_id, request))
        self._tasks[job_id] = task
        task.add_done_callback(lambda _: self._tasks.pop(job_id, None))
        return record

    def submit_create_story(self, request: CreateStoryRequest) -> JobRecord:
        job_id = f"job_{uuid.uuid4().hex[:10]}"
        record = self.store.create_job(
            job_id=job_id,
            mode="create_story",
            theme=request.theme,
            request_payload=request.model_dump(mode="json"),
            title=request.prompt[:48].strip(),
        )
        task = asyncio.create_task(self._run_create_story(job_id, request))
        self._tasks[job_id] = task
        task.add_done_callback(lambda _: self._tasks.pop(job_id, None))
        return record

    def submit_create_from_script(self, request: CreateFromScriptRequest) -> JobRecord:
        job_id = f"job_{uuid.uuid4().hex[:10]}"
        record = self.store.create_job(
            job_id=job_id,
            mode="create_story",
            theme=request.theme,
            request_payload=request.model_dump(mode="json"),
            title=(request.chat_title or "Custom Script Story").strip(),
        )
        task = asyncio.create_task(self._run_create_from_script(job_id, request))
        self._tasks[job_id] = task
        task.add_done_callback(lambda _: self._tasks.pop(job_id, None))
        return record

    def _ensure_parkour_available(self) -> None:
        if any(self.settings.parkour_dir.glob("*.mp4")):
            return
        try:
            generate_starter_parkour_clip(
                self.settings.parkour_dir,
                duration_sec=25.0,
                mock_mode=self.settings.mock_mode,
            )
        except Exception as exc:
            logger.warning("Could not auto-generate starter parkour clip: %s", exc)

    async def wait_for_job(self, job_id: str) -> Optional[JobRecord]:
        task = self._tasks.get(job_id)
        if task is not None:
            await task
        return self.store.get_job(job_id)

    async def _run_continue_reel(self, job_id: str, request: ContinueReelRequest) -> None:
        work_dir = self.settings.jobs_dir / job_id
        work_dir.mkdir(parents=True, exist_ok=True)
        provider_name: TTSProviderName = (
            "mock_ci"
            if self.settings.mock_mode
            else (request.tts_provider or self.settings.default_reel_tts_provider)
        )
        provider = get_tts_provider(provider_name, self.settings)

        try:
            self.store.update_job(job_id, status="running", progress=8, stage="Detecting platform & downloading video")
            ingested = await asyncio.to_thread(
                download_reel,
                request.reel_url,
                work_dir / "ingest",
                mock_mode=self.settings.mock_mode,
            )

            platform_label = ingested.platform.replace("_", " ").title()
            self.store.update_job(
                job_id,
                progress=24,
                stage=f"Extracting speaker voice samples ({platform_label})",
            )
            speaker_clips = await asyncio.to_thread(
                extract_speaker_voice_clips,
                ingested.audio_path,
                work_dir / "audio",
                self.settings,
            )

            self.store.update_job(job_id, progress=42, stage="Writing chat continuation with Gemini")
            script = await asyncio.to_thread(
                generate_reel_continuation,
                video_path=ingested.video_path,
                speaker_clips=speaker_clips,
                tone=request.tone,
                message_count=request.message_count,
                extra_instructions=request.extra_instructions,
                settings=self.settings,
                platform=ingested.platform,
            )
            self.store.update_job(job_id, title=script.chat_title)

            characters = self._map_characters_with_voice_refs(script, speaker_clips)

            self.store.update_job(job_id, progress=56, stage=f"Synthesizing voices ({provider.name})")
            synth_lines = await self._synthesize_script_lines(
                job_id=job_id,
                script=script,
                characters=characters,
                voice_id_overrides={},
                provider=provider,
                audio_dir=work_dir / "tts",
                progress_start=56,
                progress_end=76,
            )

            self.store.update_job(job_id, progress=80, stage="Calculating audio-synced timeline")
            await asyncio.to_thread(self._ensure_parkour_available)
            manifest_path = work_dir / "render_manifest.json"
            stitch_path = ingested.video_path if request.stitch_original_reel else None
            manifest = await asyncio.to_thread(
                build_render_manifest,
                job_id=job_id,
                theme=request.theme,
                chat_title=script.chat_title,
                characters=characters,
                synthesized_lines=synth_lines,
                parkour_dir=self.settings.parkour_dir,
                requested_background=request.background_video,
                stitch_original_reel_path=stitch_path,
                manifest_output_path=manifest_path,
            )

            self.store.update_job(
                job_id,
                progress=86,
                stage="Rendering 9:16 video with Remotion",
                manifest_path=str(manifest_path.resolve()),
            )
            output_mp4 = self.settings.outputs_dir / f"{job_id}.mp4"
            await asyncio.to_thread(
                render_video_from_manifest,
                manifest=manifest,
                renderer_dir=self.settings.renderer_dir,
                work_dir=work_dir,
                final_output_mp4=output_mp4,
                skip_render=request.skip_render,
            )

            self.store.update_job(
                job_id,
                status="completed",
                progress=100,
                stage="Completed",
                output_video_path=str(output_mp4.resolve()),
                output_video_url=f"/outputs/{output_mp4.name}",
            )
        except Exception as exc:
            logger.exception("Continue-a-Reel job %s failed", job_id)
            self.store.update_job(
                job_id,
                status="failed",
                stage="Failed",
                error=str(exc),
            )
        finally:
            await provider.cleanup()

    async def _run_create_story(self, job_id: str, request: CreateStoryRequest) -> None:
        work_dir = self.settings.jobs_dir / job_id
        work_dir.mkdir(parents=True, exist_ok=True)
        provider_name: TTSProviderName = (
            "mock_ci"
            if self.settings.mock_mode
            else (request.tts_provider or self.settings.default_story_tts_provider)
        )
        provider = get_tts_provider(provider_name, self.settings)

        try:
            self.store.update_job(job_id, status="running", progress=15, stage="Generating chat script with Gemini")
            script = await asyncio.to_thread(
                generate_story_from_prompt,
                prompt=request.prompt,
                characters=request.characters,
                tone=request.tone,
                message_count=request.message_count,
                settings=self.settings,
            )
            self.store.update_job(job_id, title=script.chat_title)

            characters = [
                CharacterSpec(
                    id=c.id,
                    name=c.name,
                    gender=c.gender,
                    side=c.side,
                    voice_ref_path=None,
                )
                for c in script.characters
            ]
            voice_id_overrides: dict[str, str] = {}
            for idx, req_char in enumerate(request.characters):
                if req_char.voice_id and idx < len(characters):
                    voice_id_overrides[characters[idx].id] = req_char.voice_id

            self.store.update_job(job_id, progress=35, stage=f"Synthesizing character voices ({provider.name})")
            synth_lines = await self._synthesize_script_lines(
                job_id=job_id,
                script=script,
                characters=characters,
                voice_id_overrides=voice_id_overrides,
                provider=provider,
                audio_dir=work_dir / "tts",
                progress_start=35,
                progress_end=72,
            )

            self.store.update_job(job_id, progress=78, stage="Calculating audio-synced timeline")
            await asyncio.to_thread(self._ensure_parkour_available)
            manifest_path = work_dir / "render_manifest.json"
            manifest = await asyncio.to_thread(
                build_render_manifest,
                job_id=job_id,
                theme=request.theme,
                chat_title=script.chat_title,
                characters=characters,
                synthesized_lines=synth_lines,
                parkour_dir=self.settings.parkour_dir,
                requested_background=request.background_video,
                stitch_original_reel_path=None,
                manifest_output_path=manifest_path,
            )

            self.store.update_job(
                job_id,
                progress=85,
                stage="Rendering 9:16 video with Remotion",
                manifest_path=str(manifest_path.resolve()),
            )
            output_mp4 = self.settings.outputs_dir / f"{job_id}.mp4"
            await asyncio.to_thread(
                render_video_from_manifest,
                manifest=manifest,
                renderer_dir=self.settings.renderer_dir,
                work_dir=work_dir,
                final_output_mp4=output_mp4,
                skip_render=request.skip_render,
            )

            self.store.update_job(
                job_id,
                status="completed",
                progress=100,
                stage="Completed",
                output_video_path=str(output_mp4.resolve()),
                output_video_url=f"/outputs/{output_mp4.name}",
            )
        except Exception as exc:
            logger.exception("Create-Story job %s failed", job_id)
            self.store.update_job(
                job_id,
                status="failed",
                stage="Failed",
                error=str(exc),
            )
        finally:
            await provider.cleanup()

    async def _run_create_from_script(self, job_id: str, request: CreateFromScriptRequest) -> None:
        work_dir = self.settings.jobs_dir / job_id
        work_dir.mkdir(parents=True, exist_ok=True)
        provider_name: TTSProviderName = (
            "mock_ci"
            if self.settings.mock_mode
            else (request.tts_provider or self.settings.default_story_tts_provider)
        )
        provider = get_tts_provider(provider_name, self.settings)

        try:
            self.store.update_job(job_id, status="running", progress=12, stage="Parsing pasted AI script")
            script = await asyncio.to_thread(
                parse_custom_script,
                request.raw_script,
                fallback_characters=request.characters or None,
                chat_title_override=request.chat_title,
            )
            self.store.update_job(job_id, title=script.chat_title)

            characters = [
                CharacterSpec(
                    id=c.id,
                    name=c.name,
                    gender=c.gender,
                    side=c.side,
                    voice_ref_path=None,
                )
                for c in script.characters
            ]
            voice_id_overrides: dict[str, str] = {}
            for idx, req_char in enumerate(request.characters):
                if req_char.voice_id and idx < len(characters):
                    voice_id_overrides[characters[idx].id] = req_char.voice_id

            self.store.update_job(
                job_id,
                progress=28,
                stage=f"Synthesizing {len(script.lines)} messages ({provider.name})",
            )
            synth_lines = await self._synthesize_script_lines(
                job_id=job_id,
                script=script,
                characters=characters,
                voice_id_overrides=voice_id_overrides,
                provider=provider,
                audio_dir=work_dir / "tts",
                progress_start=28,
                progress_end=74,
            )

            self.store.update_job(job_id, progress=78, stage="Calculating audio-synced timeline")
            await asyncio.to_thread(self._ensure_parkour_available)
            manifest_path = work_dir / "render_manifest.json"
            manifest = await asyncio.to_thread(
                build_render_manifest,
                job_id=job_id,
                theme=request.theme,
                chat_title=script.chat_title,
                characters=characters,
                synthesized_lines=synth_lines,
                parkour_dir=self.settings.parkour_dir,
                requested_background=request.background_video,
                stitch_original_reel_path=None,
                manifest_output_path=manifest_path,
            )

            self.store.update_job(
                job_id,
                progress=85,
                stage="Rendering 9:16 video with Remotion",
                manifest_path=str(manifest_path.resolve()),
            )
            output_mp4 = self.settings.outputs_dir / f"{job_id}.mp4"
            await asyncio.to_thread(
                render_video_from_manifest,
                manifest=manifest,
                renderer_dir=self.settings.renderer_dir,
                work_dir=work_dir,
                final_output_mp4=output_mp4,
                skip_render=request.skip_render,
            )

            self.store.update_job(
                job_id,
                status="completed",
                progress=100,
                stage="Completed",
                output_video_path=str(output_mp4.resolve()),
                output_video_url=f"/outputs/{output_mp4.name}",
            )
        except Exception as exc:
            logger.exception("Create-From-Script job %s failed", job_id)
            self.store.update_job(
                job_id,
                status="failed",
                stage="Failed",
                error=str(exc),
            )
        finally:
            await provider.cleanup()

    @staticmethod
    def _map_characters_with_voice_refs(
        script: StoryScript,
        speaker_clips: list[ExtractedSpeakerClip],
    ) -> list[CharacterSpec]:
        clip_by_label = {c.speaker_label: c.clip_path for c in speaker_clips}
        clip_by_gender = {c.gender_hint: c.clip_path for c in speaker_clips}
        fallback_clip = speaker_clips[0].clip_path if speaker_clips else None

        result: list[CharacterSpec] = []
        for idx, char in enumerate(script.characters):
            ref = None
            if char.speaker_label and char.speaker_label in clip_by_label:
                ref = clip_by_label[char.speaker_label]
            elif char.gender in clip_by_gender:
                ref = clip_by_gender[char.gender]
            elif idx < len(speaker_clips):
                ref = speaker_clips[idx].clip_path
            else:
                ref = fallback_clip

            result.append(
                CharacterSpec(
                    id=char.id,
                    name=char.name,
                    gender=char.gender,
                    side=char.side,
                    voice_ref_path=ref,
                )
            )
        return result

    async def _synthesize_script_lines(
        self,
        *,
        job_id: str,
        script: StoryScript,
        characters: list[CharacterSpec],
        voice_id_overrides: dict[str, str],
        provider,
        audio_dir: Path,
        progress_start: int,
        progress_end: int,
    ) -> list[SynthesizedLine]:
        audio_dir.mkdir(parents=True, exist_ok=True)
        char_map = {c.id: c for c in characters}
        default_char = characters[0]
        synth_lines: list[SynthesizedLine] = []
        total = max(1, len(script.lines))

        for idx, line in enumerate(script.lines, start=1):
            char = char_map.get(line.character_id, default_char)
            wav_path = audio_dir / f"msg_{idx:03d}.wav"
            await provider.synthesize(
                text=line.text,
                output_wav_path=wav_path,
                character_id=char.id,
                gender=char.gender,
                voice_ref_path=char.voice_ref_path,
                voice_id=voice_id_overrides.get(char.id),
                style=line.emotion,
            )
            synth_lines.append(
                SynthesizedLine(
                    character_id=char.id,
                    side=char.side,
                    text=line.text,
                    audio_path=wav_path,
                )
            )
            pct = progress_start + int((idx / total) * (progress_end - progress_start))
            self.store.update_job(
                job_id,
                progress=pct,
                stage=f"Synthesizing voices ({idx}/{total})",
            )
        return synth_lines
