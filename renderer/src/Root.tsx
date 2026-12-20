import React from "react";
import { Composition } from "remotion";
import { ChatStoryVideo } from "./compositions/ChatStoryVideo";
import { DEFAULT_MANIFEST, type RenderManifest } from "./types";

export const RemotionRoot: React.FC = () => {
  return (
    <>
      <Composition
        id="ChatStoryVideo"
        component={ChatStoryVideo}
        durationInFrames={Math.max(
          1,
          Math.ceil(DEFAULT_MANIFEST.total_duration_sec * DEFAULT_MANIFEST.fps)
        )}
        fps={DEFAULT_MANIFEST.fps}
        width={DEFAULT_MANIFEST.width}
        height={DEFAULT_MANIFEST.height}
        defaultProps={DEFAULT_MANIFEST}
        calculateMetadata={({ props }) => {
          const manifest = props as RenderManifest;
          const fps = manifest.fps || 60;
          const width = manifest.width || 1080;
          const height = manifest.height || 1920;
          const totalSec = Math.max(1.0, manifest.total_duration_sec || 5.0);
          return {
            fps,
            width,
            height,
            durationInFrames: Math.max(1, Math.ceil(totalSec * fps)),
          };
        }}
      />
    </>
  );
};
