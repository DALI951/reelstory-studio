import React from "react";
import { AbsoluteFill, Loop, OffthreadVideo, useVideoConfig } from "remotion";
import { resolveMediaSrc } from "../utils/media";

export interface ParkourBackgroundProps {
  backgroundVideoPath: string;
  backgroundStartSec: number;
  loopDurationSec?: number;
}

export const ParkourBackground: React.FC<ParkourBackgroundProps> = ({
  backgroundVideoPath,
  backgroundStartSec,
  loopDurationSec,
}) => {
  const { fps, durationInFrames } = useVideoConfig();
  const src = resolveMediaSrc(backgroundVideoPath);
  const startFromFrame = Math.max(0, Math.floor(backgroundStartSec * fps));

  // If a loop duration is known and shorter than the composition, wrap in <Loop>
  // so background parkour never freezes at EOF.
  const loopFrames =
    loopDurationSec && loopDurationSec > 0
      ? Math.max(fps, Math.floor(loopDurationSec * fps))
      : durationInFrames;

  return (
    <AbsoluteFill
      style={{
        backgroundColor: "#0c0f16",
        overflow: "hidden",
      }}
    >
      {src ? (
        loopDurationSec && loopFrames < durationInFrames ? (
          <Loop durationInFrames={loopFrames}>
            <OffthreadVideo
              src={src}
              muted
              startFrom={startFromFrame}
              style={{
                width: "100%",
                height: "100%",
                objectFit: "cover",
              }}
            />
          </Loop>
        ) : (
          <OffthreadVideo
            src={src}
            muted
            startFrom={startFromFrame}
            style={{
              width: "100%",
              height: "100%",
              objectFit: "cover",
            }}
          />
        )
      ) : (
        <AbsoluteFill
          style={{
            background:
              "radial-gradient(circle at 30% 20%, #1d3557 0%, #101828 55%, #070a10 100%)",
          }}
        />
      )}

      {/* Subtle dark vignette and center scrim so chat bubbles pop with crisp readability */}
      <AbsoluteFill
        style={{
          background:
            "radial-gradient(ellipse at center, rgba(0,0,0,0.16) 0%, rgba(0,0,0,0.44) 68%, rgba(0,0,0,0.68) 100%)",
          pointerEvents: "none",
        }}
      />
      <AbsoluteFill
        style={{
          background:
            "linear-gradient(180deg, rgba(0,0,0,0.50) 0%, rgba(0,0,0,0.12) 22%, rgba(0,0,0,0.14) 76%, rgba(0,0,0,0.58) 100%)",
          pointerEvents: "none",
        }}
      />
    </AbsoluteFill>
  );
};
