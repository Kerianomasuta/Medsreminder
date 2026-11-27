import { Inject, Injectable } from '@nestjs/common';
import { ClientProxy } from '@nestjs/microservices';
import { lastValueFrom } from 'rxjs';
import { toRpcHttpException } from '../rpc-http-exception.js';
import type { CreateDailyMessageDto } from './dto/create-daily-message.dto.js';
import type { ReactDailyMessageDto } from './dto/react-daily-message.dto.js';

export type DailyMessageActor = {
  userId: string;
  role: string;
};

export type UploadedAudioFile = {
  buffer?: Buffer;
  mimetype?: string;
  originalname?: string;
  size?: number;
};

function inferAudioMimeType(file: UploadedAudioFile): string | undefined {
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

@Injectable()
export class DailyMessagesService {
  constructor(
    @Inject('USER_SERVICE')
    private readonly userClient: ClientProxy,
  ) {}

  upsertToday(
    dto: CreateDailyMessageDto,
    audio: UploadedAudioFile | undefined,
    actor: DailyMessageActor,
  ) {
    const hasAudioFile = Boolean(audio?.buffer?.length);
    return this.send(
      { cmd: 'upsert_daily_message' },
      {
        caregiverId: actor.userId,
        actorRole: actor.role,
        patientId: dto.patientId,
        text: dto.text,
        noteTheme: dto.noteTheme,
        audioDurationSec: dto.audioDurationSec,
        clearAudio: dto.clearAudio === true,
        audioBase64: hasAudioFile ? audio!.buffer!.toString('base64') : undefined,
        audioContentType: hasAudioFile ? inferAudioMimeType(audio!) : undefined,
      },
    );
  }

  getTodayForPatient(patientId: string) {
    return this.send(
      { cmd: 'get_patient_daily_messages_today' },
      { patientId },
    );
  }

  getSentTodayForCaregiver(patientId: string, actor: DailyMessageActor) {
    return this.send(
      { cmd: 'get_caregiver_daily_message_today' },
      {
        caregiverId: actor.userId,
        actorRole: actor.role,
        patientId,
      },
    );
  }

  getAudio(messageId: string, actor: DailyMessageActor) {
    return this.send<{ contentType: string; audioBase64: string }>(
      { cmd: 'get_daily_message_audio' },
      {
        messageId,
        actorUserId: actor.userId,
        actorRole: actor.role,
      },
    );
  }

  react(messageId: string, dto: ReactDailyMessageDto, actor: DailyMessageActor) {
    return this.send(
      { cmd: 'react_daily_message' },
      {
        messageId,
        patientId: actor.userId,
        acknowledge: dto.acknowledge,
        heart: dto.heart,
      },
    );
  }

  remove(messageId: string, actor: DailyMessageActor) {
    return this.send(
      { cmd: 'delete_daily_message' },
      {
        messageId,
        actorUserId: actor.userId,
        actorRole: actor.role,
      },
    );
  }

  private async send<T>(pattern: { cmd: string }, payload: unknown): Promise<T> {
    try {
      return await lastValueFrom(this.userClient.send<T>(pattern, payload));
    } catch (error) {
      throw toRpcHttpException(error, 'User service is unavailable');
    }
  }
}
