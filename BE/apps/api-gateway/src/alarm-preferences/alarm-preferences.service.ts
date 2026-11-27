import { Inject, Injectable } from '@nestjs/common';
import { ClientProxy } from '@nestjs/microservices';
import { lastValueFrom } from 'rxjs';
import {
  inferAudioMimeType,
  type UploadedAudioFile,
} from '../common/audio-file.js';
import { toRpcHttpException } from '../rpc-http-exception.js';
import type { UpdateAlarmPreferenceDto } from './dto/update-alarm-preference.dto.js';

export type AlarmActor = {
  userId: string;
  role: string;
};

@Injectable()
export class AlarmPreferencesService {
  constructor(
    @Inject('USER_SERVICE')
    private readonly userClient: ClientProxy,
  ) {}

  getPreference(patientId: string | undefined, actor: AlarmActor) {
    return this.send(
      { cmd: 'get_alarm_preference' },
      {
        patientId,
        actorUserId: actor.userId,
        actorRole: actor.role,
      },
    );
  }

  updatePreference(
    dto: UpdateAlarmPreferenceDto,
    audio: UploadedAudioFile | undefined,
    actor: AlarmActor,
  ) {
    const hasAudioFile = Boolean(audio?.buffer?.length);
    return this.send(
      { cmd: 'update_alarm_preference' },
      {
        patientId: dto.patientId,
        actorUserId: actor.userId,
        actorRole: actor.role,
        mode: dto.mode,
        presetId: dto.presetId,
        fadeInSec: dto.fadeInSec,
        voiceDurationSec: dto.voiceDurationSec,
        clearVoice: dto.clearVoice === true,
        voiceBase64: hasAudioFile ? audio!.buffer!.toString('base64') : undefined,
        voiceContentType: hasAudioFile ? inferAudioMimeType(audio!) : undefined,
      },
    );
  }

  getVoiceAudio(patientId: string | undefined, actor: AlarmActor) {
    return this.send<{ contentType: string; voiceBase64: string }>(
      { cmd: 'get_alarm_voice_audio' },
      {
        patientId,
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
