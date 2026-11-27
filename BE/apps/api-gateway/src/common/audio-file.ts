export type UploadedAudioFile = {
  buffer?: Buffer;
  mimetype?: string;
  originalname?: string;
  size?: number;
};

export function inferAudioMimeType(file: UploadedAudioFile): string | undefined {
  const mime = file.mimetype?.split(';')[0]?.trim().toLowerCase();
  if (mime && mime !== 'application/octet-stream') {
    return file.mimetype;
  }
  const name = (file.originalname ?? '').toLowerCase();
  if (name.endsWith('.webm')) return 'audio/webm';
  if (name.endsWith('.m4a') || name.endsWith('.mp4')) return 'audio/mp4';
  if (name.endsWith('.aac')) return 'audio/aac';
  if (name.endsWith('.ogg') || name.endsWith('.opus')) return 'audio/ogg';
  if (name.endsWith('.mp3')) return 'audio/mpeg';
  if (name.endsWith('.wav')) return 'audio/wav';
  return file.mimetype;
}
