export type ChatTheme = "imessage" | "whatsapp" | "instagram_dm";
export type SpeakerSide = "left" | "right";
export type CharacterGender = "male" | "female" | "neutral";
export type SfxCue = "pop_in" | "pop_out" | null;

export interface CharacterSpec {
  id: string;
  name: string;
  gender: CharacterGender;
  side: SpeakerSide;
  voice_ref_path: string | null;
}

export interface MessageItem {
  id: number;
  character_id: string;
  side: SpeakerSide;
  text: string;
  audio_path: string;
  start_sec: number;
  duration_sec: number;
  sfx: SfxCue;
}

/**
 * Core Data Contract (`render_manifest.json`).
 * Both "Continue a Reel" and "Create Story" compile to this exact schema.
 */
export interface RenderManifest {
  [key: string]: unknown;
  job_id: string;
  theme: ChatTheme;
  chat_title: string;
  fps: number;
  width: number;
  height: number;
  background_video_path: string;
  background_start_sec: number;
  stitch_original_reel_path: string | null;
  total_duration_sec: number;
  characters: CharacterSpec[];
  messages: MessageItem[];
}

export const DEFAULT_MANIFEST: RenderManifest = {
  job_id: "preview_001",
  theme: "imessage",
  chat_title: "Maya",
  fps: 60,
  width: 1080,
  height: 1920,
  background_video_path: "",
  background_start_sec: 0,
  stitch_original_reel_path: null,
  total_duration_sec: 8.4,
  characters: [
    {
      id: "char_1",
      name: "Maya",
      gender: "female",
      side: "left",
      voice_ref_path: null,
    },
    {
      id: "char_2",
      name: "Alex",
      gender: "male",
      side: "right",
      voice_ref_path: null,
    },
  ],
  messages: [
    {
      id: 1,
      character_id: "char_1",
      side: "left",
      text: "Wait... did you just hear that upstairs?",
      audio_path: "",
      start_sec: 0.4,
      duration_sec: 2.35,
      sfx: "pop_in",
    },
    {
      id: 2,
      character_id: "char_2",
      side: "right",
      text: "I'm literally at the grocery store. Nobody should be in the house.",
      audio_path: "",
      start_sec: 3.1,
      duration_sec: 2.6,
      sfx: "pop_out",
    },
    {
      id: 3,
      character_id: "char_1",
      side: "left",
      text: "Then who is knocking on the bedroom door right now?!",
      audio_path: "",
      start_sec: 6.05,
      duration_sec: 2.0,
      sfx: "pop_in",
    },
  ],
};
