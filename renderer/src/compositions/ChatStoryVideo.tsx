import React, { useMemo } from "react";
import {
  AbsoluteFill,
  Audio,
  Sequence,
  spring,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import {
  ChatBubble,
  ChatHeader,
  TypingIndicator,
  getCardContainerBackground,
} from "../components/ChatBubble";
import { ParkourBackground } from "../components/ParkourBackground";
import type { CharacterSpec, MessageItem, RenderManifest } from "../types";
import { resolveMediaSrc } from "../utils/media";

const VIEWPORT_HEIGHT_PX = 1040;
const TYPING_LEAD_SEC = 0.32;

function estimateMessageHeight(text: string, showSenderName: boolean): number {
  const charsPerLine = 26;
  const lines = Math.max(1, Math.ceil(text.length / charsPerLine));
  const textHeight = lines * 45 + 40;
  const senderPadding = showSenderName ? 32 : 0;
  return textHeight + senderPadding + 22;
}

export const ChatStoryVideo: React.FC<RenderManifest> = (manifest) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const currentSec = frame / fps;

  const characterMap = useMemo(() => {
    const map = new Map<string, CharacterSpec>();
    for (const c of manifest.characters) {
      map.set(c.id, c);
    }
    return map;
  }, [manifest.characters]);

  const showSenderNames = manifest.characters.length > 2;

  const visibleMessages: MessageItem[] = manifest.messages.filter(
    (msg) => currentSec >= msg.start_sec
  );

  // Show typing indicator right before an upcoming left-side reply
  const nextIncomingMessage = manifest.messages.find(
    (msg) =>
      msg.side === "left" &&
      currentSec >= Math.max(0, msg.start_sec - TYPING_LEAD_SEC) &&
      currentSec < msg.start_sec
  );

  // Smooth auto-scroll: accumulate heights of visible bubbles and ease upward when exceeding viewport
  const scrollTargetPx = useMemo(() => {
    let totalHeight = 0;
    for (const msg of visibleMessages) {
      totalHeight += estimateMessageHeight(
        msg.text,
        showSenderNames && msg.side === "left"
      );
    }
    if (nextIncomingMessage) {
      totalHeight += 80;
    }
    return Math.max(0, totalHeight - (VIEWPORT_HEIGHT_PX - 120));
  }, [visibleMessages, nextIncomingMessage, showSenderNames]);

  const previousScrollTargetPx = useMemo(() => {
    if (visibleMessages.length <= 1) {
      return 0;
    }
    let totalHeight = 0;
    for (const msg of visibleMessages.slice(0, -1)) {
      totalHeight += estimateMessageHeight(
        msg.text,
        showSenderNames && msg.side === "left"
      );
    }
    return Math.max(0, totalHeight - (VIEWPORT_HEIGHT_PX - 120));
  }, [visibleMessages, showSenderNames]);

  const latestMessage = visibleMessages[visibleMessages.length - 1];
  const latestStartFrame = latestMessage
    ? Math.round(latestMessage.start_sec * fps)
    : 0;

  const scrollSpring = latestMessage
    ? spring({
        frame: Math.max(0, frame - latestStartFrame),
        fps,
        config: {
          damping: 18,
          stiffness: 140,
          mass: 0.9,
        },
      })
    : 1;

  const animatedScrollY =
    previousScrollTargetPx +
    (scrollTargetPx - previousScrollTargetPx) * scrollSpring;

  return (
    <AbsoluteFill
      style={{
        fontFamily:
          '-apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", Roboto, Helvetica, Arial, sans-serif',
      }}
    >
      <ParkourBackground
        backgroundVideoPath={manifest.background_video_path}
        backgroundStartSec={manifest.background_start_sec}
      />

      {/* Centered Phone Chat Overlay Card in 9:16 social safe-zone */}
      <AbsoluteFill
        style={{
          justifyContent: "center",
          alignItems: "center",
          padding: "160px 64px 220px 64px",
        }}
      >
        <div
          style={{
            width: "100%",
            maxWidth: 940,
            borderRadius: 42,
            overflow: "hidden",
            background: getCardContainerBackground(manifest.theme),
            border: "1px solid rgba(255, 255, 255, 0.16)",
            boxShadow: "0 28px 80px rgba(0, 0, 0, 0.58)",
            display: "flex",
            flexDirection: "column",
            backdropFilter: "blur(14px)",
          }}
        >
          <ChatHeader title={manifest.chat_title} theme={manifest.theme} />

          <div
            style={{
              height: VIEWPORT_HEIGHT_PX,
              overflow: "hidden",
              padding: "30px 28px",
              position: "relative",
              boxSizing: "border-box",
            }}
          >
            <div
              style={{
                transform: `translateY(-${animatedScrollY}px)`,
                willChange: "transform",
              }}
            >
              {visibleMessages.map((msg) => (
                <ChatBubble
                  key={msg.id}
                  message={msg}
                  character={characterMap.get(msg.character_id)}
                  theme={manifest.theme}
                  showSenderName={showSenderNames}
                />
              ))}
              {nextIncomingMessage && (
                <TypingIndicator theme={manifest.theme} />
              )}
            </div>
          </div>
        </div>
      </AbsoluteFill>

      {/* Synced per-message TTS dialogue audio + SFX cues */}
      {manifest.messages.map((msg) => {
        const startFrame = Math.max(0, Math.round(msg.start_sec * fps));
        const durationFrames = Math.max(
          1,
          Math.ceil(msg.duration_sec * fps) + Math.round(0.2 * fps)
        );
        const audioSrc = resolveMediaSrc(msg.audio_path);
        const sfxFile =
          msg.sfx === "pop_in"
            ? staticFile("sfx/pop_in.wav")
            : msg.sfx === "pop_out"
              ? staticFile("sfx/pop_out.wav")
              : null;

        return (
          <React.Fragment key={`audio-${msg.id}`}>
            {sfxFile && (
              <Sequence
                from={startFrame}
                durationInFrames={Math.round(0.4 * fps)}
              >
                <Audio src={sfxFile} volume={0.45} />
              </Sequence>
            )}
            {audioSrc && (
              <Sequence from={startFrame} durationInFrames={durationFrames}>
                <Audio src={audioSrc} volume={1.0} />
              </Sequence>
            )}
          </React.Fragment>
        );
      })}
    </AbsoluteFill>
  );
};
