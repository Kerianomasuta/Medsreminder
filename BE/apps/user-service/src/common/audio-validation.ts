export const MAX_VOICE_AUDIO_SECONDS = 10;
export const MAX_VOICE_AUDIO_BYTES = 512 * 1024;

const ALLOWED_AUDIO_MIME_TYPES = new Set([
  'audio/mp4',
  'audio/m4a',
  'audio/x-m4a',
  'audio/aac',
  'audio/webm',
  'audio/ogg',
  'audio/opus',
  'audio/mpeg',
  'audio/mp3',
  'audio/wav',
  'audio/x-wav',
]);

export function normalizeAudioMimeType(raw?: string | null): string | null {
  if (!raw) return null;
  const base = raw.split(';')[0]?.trim().toLowerCase();
  if (!base) return null;
  return ALLOWED_AUDIO_MIME_TYPES.has(base) ? base : null;
}
