import { Injectable } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { ErrorHandling } from '@lib/error-handling';
import {
  MAX_VOICE_AUDIO_BYTES,
  MAX_VOICE_AUDIO_SECONDS,
  normalizeAudioMimeType,
} from '../common/audio-validation.js';
import {
  PatientCaregiverLink,
  PatientCaregiverLinkDocument,
} from '../users/schema/patient-caregiver-link.schema.js';
import { User, UserDocument } from '../users/schema/user.schema.js';
import { UserService } from '../users/user.service.js';
import {
  ALARM_PRESET_IDS,
  ALARM_SOUND_MODES,
  AlarmPreference,
  AlarmPreferenceDocument,
  type AlarmPresetId,
  type AlarmSoundMode,
} from './schema/alarm-preference.schema.js';

export type GetAlarmPreferenceInput = {
  patientId?: string;
  actorUserId: string;
  actorRole: string;
};

export type UpdateAlarmPreferenceInput = {
  patientId?: string;
  actorUserId: string;
  actorRole: string;
  mode?: string;
  presetId?: string | null;
  fadeInSec?: number;
  voiceBase64?: string | null;
  voiceContentType?: string | null;
  voiceDurationSec?: number | null;
  clearVoice?: boolean;
};

@Injectable()
export class AlarmPreferencesService {
  constructor(
    @InjectModel(AlarmPreference.name)
    private readonly preferenceModel: Model<AlarmPreferenceDocument>,
    @InjectModel(PatientCaregiverLink.name)
    private readonly linkModel: Model<PatientCaregiverLinkDocument>,
    @InjectModel(User.name)
    private readonly userModel: Model<UserDocument>,
    private readonly userService: UserService,
  ) {}

  async hasPremiumForPatient(patientId: string): Promise<boolean> {
    const own = await this.userService.getPremium(patientId);
    if (own?.isPremium === true) {
      return true;
    }

    const links = await this.linkModel
      .find({ patient: patientId, status: 'ACTIVE' })
      .populate('caregiver', 'isPremium premiumExpiresAt role')
      .exec();

    const now = Date.now();
    for (const link of links) {
      const cg = link.caregiver;
      if (!cg || cg instanceof Types.ObjectId) continue;
      const caregiver = cg as UserDocument;
      if (caregiver.role !== 'CARE_GIVER') continue;
      if (caregiver.isPremium !== true) continue;
      const exp = caregiver.premiumExpiresAt;
      if (!exp || exp.getTime() > now) {
        return true;
      }
    }
    return false;
  }

  async getPreference(input: GetAlarmPreferenceInput) {
    const actorUserId = this.requireObjectId(input.actorUserId, 'actorUserId');
    const targetPatientId =
      input.actorRole === 'PATIENT'
        ? actorUserId
        : this.requireObjectId(input.patientId, 'patientId');

    await this.assertCanAccess(targetPatientId, actorUserId, input.actorRole);

    const [doc, vipUnlocked] = await Promise.all([
      this.preferenceModel
        .findOne({ patient: targetPatientId })
        .populate('updatedBy', 'fullName')
        .exec(),
      this.hasPremiumForPatient(targetPatientId),
    ]);

    return this.serialize(targetPatientId, doc, vipUnlocked);
  }

  async updatePreference(input: UpdateAlarmPreferenceInput) {
    const actorUserId = this.requireObjectId(input.actorUserId, 'actorUserId');
    const targetPatientId =
      input.actorRole === 'PATIENT'
        ? actorUserId
        : this.requireObjectId(input.patientId, 'patientId');

    await this.assertCanAccess(targetPatientId, actorUserId, input.actorRole);

    const vipUnlocked =
      input.actorRole === 'ADMIN' ||
      (await this.hasPremiumForPatient(targetPatientId));

    const mode = this.normalizeMode(input.mode);
    if (mode !== 'SYSTEM' && !vipUnlocked) {
      throw ErrorHandling.Forbidden(
        'Tính năng tùy chỉnh chuông báo thức chỉ mở cho tài khoản Premium.',
      );
    }

    const fadeInRaw = input.fadeInSec ?? 5;
    if (!Number.isFinite(fadeInRaw) || fadeInRaw < 0 || fadeInRaw > 10) {
      throw ErrorHandling.BadRequest('Thời gian tăng âm dần phải từ 0 đến 10 giây.');
    }
    const fadeInSec = Math.round(fadeInRaw);
    if (fadeInSec > 0 && !vipUnlocked) {
      throw ErrorHandling.Forbidden(
        'Tính năng tăng âm lượng từ từ chỉ mở cho tài khoản Premium.',
      );
    }

    let presetId: AlarmPresetId | null = null;
    if (mode === 'PRESET') {
      presetId = this.normalizePresetId(input.presetId);
      if (!presetId) {
        throw ErrorHandling.BadRequest('Vui lòng chọn một âm thanh có sẵn hợp lệ.');
      }
    }

    const existing = await this.preferenceModel
      .findOne({ patient: targetPatientId })
      .select('+voiceData +voiceContentType')
      .exec();

    const clearVoice = input.clearVoice === true;
    const hasNewVoice = Boolean(input.voiceBase64 && input.voiceBase64.length > 0);

    let nextVoiceData: string | null = existing?.voiceData ?? null;
    let nextVoiceMime: string | null = existing?.voiceContentType ?? null;
    let nextVoiceDuration: number | null = existing?.voiceDurationSec ?? null;
    let nextVoiceUpdatedAt: Date | null = existing?.voiceUpdatedAt ?? null;

    if (clearVoice && !hasNewVoice) {
      nextVoiceData = null;
      nextVoiceMime = null;
      nextVoiceDuration = null;
      nextVoiceUpdatedAt = null;
    } else if (hasNewVoice) {
      const normalizedMime = normalizeAudioMimeType(input.voiceContentType);
      if (!normalizedMime) {
        throw ErrorHandling.BadRequest(
          'Định dạng âm thanh không được hỗ trợ (M4A, AAC, WebM, OGG, MP3, WAV).',
        );
      }
      const buffer = Buffer.from(input.voiceBase64!, 'base64');
      if (buffer.length === 0) {
        throw ErrorHandling.BadRequest('File ghi âm chuông bị trống.');
      }
      if (buffer.length > MAX_VOICE_AUDIO_BYTES) {
        throw ErrorHandling.BadRequest(
          'File ghi âm chuông quá lớn (tối đa 512 KB cho 10 giây).',
        );
      }
      const duration = Number(input.voiceDurationSec ?? 0);
      if (
        !Number.isFinite(duration) ||
        duration <= 0 ||
        duration > MAX_VOICE_AUDIO_SECONDS
      ) {
        throw ErrorHandling.BadRequest(
          `Độ dài giọng nói chuông phải từ 1 đến ${MAX_VOICE_AUDIO_SECONDS} giây.`,
        );
      }
      nextVoiceData = input.voiceBase64!;
      nextVoiceMime = normalizedMime;
      nextVoiceDuration = Math.round(duration * 10) / 10;
      nextVoiceUpdatedAt = new Date();
    }

    const hasVoiceAudio = Boolean(nextVoiceData && nextVoiceMime);
    if (mode === 'CAREGIVER_VOICE' && !hasVoiceAudio) {
      throw ErrorHandling.BadRequest(
        'Vui lòng ghi âm lời nhắn 10 giây trước khi chọn làm chuông báo thức.',
      );
    }

    const actorUser = await this.userModel
      .findById(actorUserId)
      .select('fullName')
      .exec();

    const saved = await this.preferenceModel
      .findOneAndUpdate(
        { patient: targetPatientId },
        {
          $set: {
            mode,
            presetId,
            fadeInSec,
            voiceData: nextVoiceData,
            voiceContentType: nextVoiceMime,
            voiceDurationSec: hasVoiceAudio ? nextVoiceDuration : null,
            hasVoiceAudio,
            voiceUpdatedAt: nextVoiceUpdatedAt,
            updatedBy: new Types.ObjectId(actorUserId),
            updatedByRole: input.actorRole,
          },
        },
        { upsert: true, new: true },
      )
      .exec();

    return this.serialize(
      targetPatientId,
      saved,
      vipUnlocked,
      actorUser?.fullName ?? null,
    );
  }

  async getVoiceAudio(input: GetAlarmPreferenceInput) {
    const actorUserId = this.requireObjectId(input.actorUserId, 'actorUserId');
    const targetPatientId =
      input.actorRole === 'PATIENT'
        ? actorUserId
        : this.requireObjectId(input.patientId, 'patientId');

    await this.assertCanAccess(targetPatientId, actorUserId, input.actorRole);

    const doc = await this.preferenceModel
      .findOne({ patient: targetPatientId })
      .select('+voiceData +voiceContentType')
      .exec();

    if (!doc || !doc.hasVoiceAudio || !doc.voiceData) {
      throw ErrorHandling.NotFound('Chưa có file ghi âm chuông báo thức.');
    }

    return {
      contentType: doc.voiceContentType ?? 'audio/mp4',
      voiceBase64: doc.voiceData,
    };
  }

  private async assertCanAccess(
    patientId: string,
    actorUserId: string,
    actorRole: string,
  ) {
    if (actorRole === 'ADMIN') {
      const exists = await this.userModel.exists({ _id: patientId });
      if (!exists) throw ErrorHandling.NotFound('Patient not found');
      return;
    }
    if (actorRole === 'PATIENT') {
      if (actorUserId !== patientId) {
        throw ErrorHandling.Forbidden('Bạn không thể truy cập cài đặt của người khác.');
      }
      return;
    }
    if (actorRole === 'CARE_GIVER') {
      const link = await this.linkModel
        .exists({
          patient: patientId,
          caregiver: actorUserId,
          status: 'ACTIVE',
        })
        .exec();
      if (!link) {
        throw ErrorHandling.Forbidden(
          'Bạn chưa có liên kết đang hoạt động với bệnh nhân này.',
        );
      }
      return;
    }
    throw ErrorHandling.Forbidden('Role cannot access alarm preferences.');
  }

  private normalizeMode(raw?: string): AlarmSoundMode {
    const upper = raw?.trim().toUpperCase();
    if (upper && (ALARM_SOUND_MODES as readonly string[]).includes(upper)) {
      return upper as AlarmSoundMode;
    }
    if (raw !== undefined) {
      throw ErrorHandling.BadRequest('Loại chuông báo thức không hợp lệ.');
    }
    return 'SYSTEM';
  }

  private normalizePresetId(raw?: string | null): AlarmPresetId | null {
    const lower = raw?.trim().toLowerCase();
    if (lower && (ALARM_PRESET_IDS as readonly string[]).includes(lower)) {
      return lower as AlarmPresetId;
    }
    return null;
  }

  private serialize(
    patientId: string,
    doc: AlarmPreferenceDocument | null,
    vipUnlocked: boolean,
    fallbackUpdatedByName?: string | null,
  ) {
    const updatedByRef = doc?.updatedBy as unknown as { fullName?: string } | null;
    const hasVoiceAudio = doc?.hasVoiceAudio === true;
    const updatedByName =
      updatedByRef?.fullName ?? fallbackUpdatedByName ?? null;

    return {
      patientId,
      mode: doc?.mode ?? 'SYSTEM',
      presetId: doc?.presetId ?? null,
      fadeInSec: doc?.fadeInSec ?? 0,
      hasVoiceAudio,
      voiceUrl: hasVoiceAudio
        ? `/api/v1/alarm-preferences/voice?patientId=${patientId}`
        : null,
      voiceDurationSec: hasVoiceAudio ? (doc?.voiceDurationSec ?? null) : null,
      voiceUpdatedAt: hasVoiceAudio ? (doc?.voiceUpdatedAt ?? null) : null,
      vipUnlocked,
      updatedByName,
      updatedByRole: doc?.updatedByRole ?? null,
      updatedAt: doc?.updatedAt ?? null,
    };
  }

  private requireObjectId(value: string | undefined, label: string): string {
    if (!value || !/^[0-9a-f]{24}$/i.test(value)) {
      throw ErrorHandling.BadRequest(`${label} must be a valid ObjectId`);
    }
    return value;
  }
}
