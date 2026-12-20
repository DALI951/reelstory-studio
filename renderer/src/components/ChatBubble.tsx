import React from "react";
import { interpolate, spring, useCurrentFrame, useVideoConfig } from "remotion";
import type { CharacterSpec, ChatTheme, MessageItem } from "../types";

interface ThemePalette {
  headerBg: string;
  headerBorder: string;
  headerTitle: string;
  headerSub: string;
  avatarBg: string;
  avatarText: string;
  cardBg: string;
  leftBubbleBg: string;
  leftBubbleText: string;
  rightBubbleBg: string;
  rightBubbleText: string;
  nameLabelColor: string;
  timestampColor: string;
  accentColor: string;
  subtitleText: string;
}

const THEME_PALETTES: Record<ChatTheme, ThemePalette> = {
  imessage: {
    headerBg: "rgba(24, 24, 28, 0.90)",
    headerBorder: "rgba(255, 255, 255, 0.12)",
    headerTitle: "#FFFFFF",
    headerSub: "#8E8E93",
    avatarBg: "linear-gradient(135deg, #5AC8FA 0%, #007AFF 100%)",
    avatarText: "#FFFFFF",
    cardBg: "rgba(18, 18, 22, 0.78)",
    leftBubbleBg: "#2C2C2E",
    leftBubbleText: "#FFFFFF",
    rightBubbleBg: "#0A84FF",
    rightBubbleText: "#FFFFFF",
    nameLabelColor: "#AEAEB2",
    timestampColor: "rgba(255,255,255,0.55)",
    accentColor: "#0A84FF",
    subtitleText: "iMessage",
  },
  whatsapp: {
    headerBg: "rgba(17, 27, 33, 0.94)",
    headerBorder: "rgba(255, 255, 255, 0.10)",
    headerTitle: "#E9EDEF",
    headerSub: "#8696A0",
    avatarBg: "linear-gradient(135deg, #25D366 0%, #128C7E 100%)",
    avatarText: "#FFFFFF",
    cardBg: "rgba(11, 20, 26, 0.80)",
    leftBubbleBg: "#202C33",
    leftBubbleText: "#E9EDEF",
    rightBubbleBg: "#005C4B",
    rightBubbleText: "#E9EDEF",
    nameLabelColor: "#53BDEB",
    timestampColor: "rgba(233,237,239,0.58)",
    accentColor: "#25D366",
    subtitleText: "online",
  },
  instagram_dm: {
    headerBg: "rgba(18, 18, 20, 0.92)",
    headerBorder: "rgba(255, 255, 255, 0.12)",
    headerTitle: "#FAFAFA",
    headerSub: "#A8A8A8",
    avatarBg: "linear-gradient(135deg, #F58529 0%, #DD2A7B 55%, #8134AF 100%)",
    avatarText: "#FFFFFF",
    cardBg: "rgba(12, 12, 14, 0.78)",
    leftBubbleBg: "#262626",
    leftBubbleText: "#FAFAFA",
    rightBubbleBg: "linear-gradient(135deg, #7928CA 0%, #3897F0 100%)",
    rightBubbleText: "#FFFFFF",
    nameLabelColor: "#B8B8B8",
    timestampColor: "rgba(255,255,255,0.55)",
    accentColor: "#DD2A7B",
    subtitleText: "Active now",
  },
};

export interface ChatHeaderProps {
  title: string;
  theme: ChatTheme;
}

export const ChatHeader: React.FC<ChatHeaderProps> = ({ title, theme }) => {
  const palette = THEME_PALETTES[theme] ?? THEME_PALETTES.imessage;
  const initials = (title.trim()[0] || "R").toUpperCase();

  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        padding: "24px 28px",
        background: palette.headerBg,
        borderBottom: `1px solid ${palette.headerBorder}`,
        backdropFilter: "blur(18px)",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 18 }}>
        <div
          style={{
            color: palette.accentColor,
            fontSize: 34,
            fontWeight: 700,
            lineHeight: 1,
            marginRight: 4,
          }}
        >
          ‹
        </div>
        <div
          style={{
            width: 68,
            height: 68,
            borderRadius: "50%",
            background: palette.avatarBg,
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            color: palette.avatarText,
            fontSize: 30,
            fontWeight: 800,
            boxShadow: "0 4px 14px rgba(0,0,0,0.35)",
          }}
        >
          {initials}
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <div
            style={{
              color: palette.headerTitle,
              fontSize: 34,
              fontWeight: 700,
              letterSpacing: -0.4,
            }}
          >
            {title}
          </div>
          <div
            style={{
              color: palette.headerSub,
              fontSize: 22,
              fontWeight: 500,
            }}
          >
            {palette.subtitleText}
          </div>
        </div>
      </div>

      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
        }}
      >
        <div
          style={{
            width: 14,
            height: 14,
            borderRadius: "50%",
            backgroundColor: theme === "whatsapp" ? "#25D366" : "#30D158",
          }}
        />
      </div>
    </div>
  );
};

export interface ChatBubbleProps {
  message: MessageItem;
  character?: CharacterSpec;
  theme: ChatTheme;
  showSenderName: boolean;
}

export const ChatBubble: React.FC<ChatBubbleProps> = ({
  message,
  character,
  theme,
  showSenderName,
}) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const palette = THEME_PALETTES[theme] ?? THEME_PALETTES.imessage;

  const startFrame = Math.round(message.start_sec * fps);
  const localFrame = frame - startFrame;
  if (localFrame < 0) {
    return null;
  }

  const popProgress = spring({
    frame: localFrame,
    fps,
    config: {
      damping: 15,
      stiffness: 220,
      mass: 0.72,
    },
  });

  const translateY = interpolate(popProgress, [0, 1], [34, 0]);
  const scale = interpolate(popProgress, [0, 1], [0.84, 1]);
  const opacity = interpolate(localFrame, [0, 6], [0, 1], {
    extrapolateLeft: "clamp",
    extrapolateRight: "clamp",
  });

  const isRight = message.side === "right";
  const bubbleBg = isRight ? palette.rightBubbleBg : palette.leftBubbleBg;
  const bubbleText = isRight ? palette.rightBubbleText : palette.leftBubbleText;

  const borderRadius =
    theme === "whatsapp"
      ? isRight
        ? "24px 8px 24px 24px"
        : "8px 24px 24px 24px"
      : isRight
        ? "28px 28px 8px 28px"
        : "28px 28px 28px 8px";

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        alignItems: isRight ? "flex-end" : "flex-start",
        marginBottom: 20,
        opacity,
        transform: `translateY(${translateY}px) scale(${scale})`,
        transformOrigin: isRight ? "bottom right" : "bottom left",
      }}
    >
      {showSenderName && character && !isRight && (
        <div
          style={{
            color: palette.nameLabelColor,
            fontSize: 22,
            fontWeight: 600,
            marginLeft: 14,
            marginBottom: 6,
          }}
        >
          {character.name}
        </div>
      )}

      <div
        style={{
          maxWidth: "82%",
          background: bubbleBg,
          color: bubbleText,
          padding: "20px 26px",
          borderRadius,
          fontSize: 34,
          lineHeight: 1.32,
          fontWeight: 500,
          letterSpacing: -0.2,
          boxShadow: "0 8px 24px rgba(0, 0, 0, 0.28)",
          wordBreak: "break-word",
        }}
      >
        <span>{message.text}</span>
        {theme === "whatsapp" && (
          <span
            style={{
              display: "inline-block",
              marginLeft: 14,
              fontSize: 20,
              color: palette.timestampColor,
              verticalAlign: "bottom",
            }}
          >
            {isRight ? "✓✓" : ""}
          </span>
        )}
      </div>
    </div>
  );
};

export interface TypingIndicatorProps {
  theme: ChatTheme;
}

export const TypingIndicator: React.FC<TypingIndicatorProps> = ({ theme }) => {
  const frame = useCurrentFrame();
  const palette = THEME_PALETTES[theme] ?? THEME_PALETTES.imessage;

  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        gap: 10,
        background: palette.leftBubbleBg,
        padding: "18px 24px",
        borderRadius: "28px 28px 28px 8px",
        width: "fit-content",
        marginBottom: 18,
        boxShadow: "0 6px 18px rgba(0, 0, 0, 0.24)",
      }}
    >
      {[0, 1, 2].map((dotIndex) => {
        const phase = (frame + dotIndex * 8) % 24;
        const bounce = interpolate(phase, [0, 8, 16, 24], [0, -7, 0, 0]);
        const dotOpacity = interpolate(phase, [0, 8, 16, 24], [0.45, 1, 0.45, 0.45]);
        return (
          <div
            key={dotIndex}
            style={{
              width: 14,
              height: 14,
              borderRadius: "50%",
              backgroundColor: palette.leftBubbleText,
              opacity: dotOpacity,
              transform: `translateY(${bounce}px)`,
            }}
          />
        );
      })}
    </div>
  );
};

export function getCardContainerBackground(theme: ChatTheme): string {
  return (THEME_PALETTES[theme] ?? THEME_PALETTES.imessage).cardBg;
}
