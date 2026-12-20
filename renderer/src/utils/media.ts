import { staticFile } from "remotion";

/**
 * Resolves a media path from render_manifest / remotion props into a URL
 * Chromium can safely load inside Remotion.
 */
export function resolveMediaSrc(rawPath: string): string {
  const trimmed = rawPath.trim();
  if (!trimmed) {
    return "";
  }
  if (
    trimmed.startsWith("http://") ||
    trimmed.startsWith("https://") ||
    trimmed.startsWith("data:") ||
    trimmed.startsWith("blob:")
  ) {
    return trimmed;
  }
  const normalized = trimmed.replace(/\\/g, "/").replace(/^\/+/, "");
  return staticFile(normalized);
}
