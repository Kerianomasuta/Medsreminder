import { Injectable } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { ErrorHandling } from '@lib/error-handling';
import {
  PatientCaregiverLink,
  PatientCaregiverLinkDocument,
} from '../users/schema/patient-caregiver-link.schema.js';
import { User, UserDocument } from '../users/schema/user.schema.js';
import { UserService } from '../users/user.service.js';
import {
  DAILY_MESSAGE_THEMES,
  DailyMessage,
  DailyMessageDocument,
  type DailyMessageTheme,
} from './schema/daily-message.schema.js';

export const MAX_DAILY_MESSAGE_TEXT_LENGTH = 240;
export const MAX_DAILY_MESSAGE_AUDIO_SECONDS = 10;
export const MAX_DAILY_MESSAGE_AUDIO_BYTES = 512 * 1024;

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

export type UpsertDailyMessageInput = {
  caregiverId: string;
  actorRole: string;
  patientId: string;
  text?: string | null;
  noteTheme?: string;
  audioBase64?: string | null;
  audioContentType?: string | null;
  audioDurationSec?: number | null;
  clearAudio?: boolean;
};

export type ReactDailyMessageInput = {
  messageId: string;
  patientId: string;
  acknowledge?: boolean;
  heart?: boolean;
};

export function todayInVietnam(now = new Date()): string {
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

export function normalizeAudioMimeType(raw?: string | null): string | null {
  if (!raw) return null;
  const base = raw.split(';')[0]?.trim().toLowerCase();
  if (!base) return null;
  return ALLOWED_AUDIO_MIME_TYPES.has(base) ? base : null;
}

@Injectable()
export class DailyMessagesService {
  constructor(
    @InjectModel(DailyMessage.name)
    private readonly messageModel: Model<DailyMessageDocument>,
    @InjectModel(PatientCaregiverLink.name)
    private readonly linkModel: Model<PatientCaregiverLinkDocument>,
    @InjectModel(User.name)
    private readonly userModel: Model<UserDocument>,
    private readonly userService: UserService,
  ) {}

  async upsertTodayMessage(input: UpsertDailyMessageInput) {
    const caregiverId = this.requireObjectId(input.caregiverId, 'caregiverId');
    const patientId = this.requireObjectId(input.patientId, 'patientId');

    if (input.actorRole !== 'ADMIN') {
      const premium = await this.userService.getPremium(caregiverId);
      if (premium?.isPremium !== true) {
        throw ErrorHandling.Forbidden(
          'Tính năng gửi thông điệp mỗi ngày chỉ mở cho tài khoản Premium.',
        );
      }
      await this.requireActiveLink(patientId, caregiverId);
    } else {
      const patientExists = await this.userModel.exists({ _id: patientId });
      if (!patientExists) {
        throw ErrorHandling.NotFound('Patient not found');
      }
    }

    const theme = this.normalizeTheme(input.noteTheme);
    const trimmedText = input.text?.trim() ?? '';
    if (trimmedText.length > MAX_DAILY_MESSAGE_TEXT_LENGTH) {
      throw ErrorHandling.BadRequest(
        `Lời nhắn tối đa ${MAX_DAILY_MESSAGE_TEXT_LENGTH} ký tự.`,
      );
    }
    const cleanText = trimmedText.length > 0 ? trimmedText : null;

    const targetDate = todayInVietnam();
    const existing = await this.messageModel
      .findOne({ patient: patientId, caregiver: caregiverId, targetDate })
      .select('+audioData +audioContentType')
      .exec();

    const clearAudio = input.clearAudio === true;
    const hasNewAudio = Boolean(input.audioBase64 && input.audioBase64.length > 0);

    let nextAudioData: string | null = existing?.audioData ?? null;
    let nextAudioContentType: string | null = existing?.audioContentType ?? null;
    let nextAudioDurationSec: number | null = existing?.audioDurationSec ?? null;

    if (clearAudio && !hasNewAudio) {
      nextAudioData = null;
      nextAudioContentType = null;
      nextAudioDurationSec = null;
    } else if (hasNewAudio) {
      const normalizedMime = normalizeAudioMimeType(input.audioContentType);
      if (!normalizedMime) {
        throw ErrorHandling.BadRequest(
          'Định dạng âm thanh không được hỗ trợ (hỗ trợ M4A, AAC, WebM, OGG, MP3, WAV).',
        );
      }
      const audioBuffer = Buffer.from(input.audioBase64!, 'base64');
      if (audioBuffer.length === 0) {
        throw ErrorHandling.BadRequest('File ghi âm bị trống.');
      }
      if (audioBuffer.length > MAX_DAILY_MESSAGE_AUDIO_BYTES) {
        throw ErrorHandling.BadRequest(
          'File ghi âm quá lớn (tối đa 512 KB cho đoạn 10 giây).',
        );
      }
      const duration = Number(input.audioDurationSec ?? 0);
      if (!Number.isFinite(duration) || duration <= 0 || duration > MAX_DAILY_MESSAGE_AUDIO_SECONDS) {
        throw ErrorHandling.BadRequest(
          `Độ dài đoạn ghi âm phải từ 1 đến ${MAX_DAILY_MESSAGE_AUDIO_SECONDS} giây.`,
        );
      }
      nextAudioData = input.audioBase64!;
      nextAudioContentType = normalizedMime;
      nextAudioDurationSec = Math.round(duration * 10) / 10;
    }

    const hasAudio = Boolean(nextAudioData && nextAudioContentType);
    if (!cleanText && !hasAudio) {
      throw ErrorHandling.BadRequest(
        'Vui lòng nhập lời nhắn văn bản hoặc ghi âm tối đa 10 giây.',
      );
    }

    const caregiverUser = await this.userModel
      .findById(caregiverId)
      .select('fullName')
      .exec();

    const saved = await this.messageModel
      .findOneAndUpdate(
        { patient: patientId, caregiver: caregiverId, targetDate },
        {
          $set: {
            text: cleanText,
            noteTheme: theme,
            audioData: nextAudioData,
            audioContentType: nextAudioContentType,
            audioDurationSec: hasAudio ? nextAudioDurationSec : null,
            hasAudio,
            acknowledgedAt: null,
            heartedAt: null,
          },
        },
        { upsert: true, new: true },
      )
      .exec();

    return this.serialize(saved, caregiverUser?.fullName ?? 'Người thân');
  }

  async getTodayForPatient(patientIdRaw: string) {
    const patientId = this.requireObjectId(patientIdRaw, 'patientId');
    const targetDate = todayInVietnam();
    const docs = await this.messageModel
      .find({ patient: patientId, targetDate })
      .sort({ updatedAt: -1 })
      .populate('caregiver', 'fullName')
      .exec();

    return {
      date: targetDate,
      messages: docs.map((doc) => this.serialize(doc)),
    };
  }

  async getSentTodayForCaregiver(input: {
    caregiverId: string;
    actorRole: string;
    patientId: string;
  }) {
    const caregiverId = this.requireObjectId(input.caregiverId, 'caregiverId');
    const patientId = this.requireObjectId(input.patientId, 'patientId');

    if (input.actorRole !== 'ADMIN') {
      await this.requireActiveLink(patientId, caregiverId);
    }

    const targetDate = todayInVietnam();
    const doc = await this.messageModel
      .findOne({ patient: patientId, caregiver: caregiverId, targetDate })
      .populate('caregiver', 'fullName')
      .exec();

    return {
      date: targetDate,
      message: doc ? this.serialize(doc) : null,
    };
  }

  async getAudio(input: {
    messageId: string;
    actorUserId: string;
    actorRole: string;
  }) {
    const messageId = this.requireObjectId(input.messageId, 'messageId');
    const actorUserId = this.requireObjectId(input.actorUserId, 'actorUserId');

    const doc = await this.messageModel
      .findById(messageId)
      .select('+audioData +audioContentType')
      .exec();
    if (!doc || !doc.hasAudio || !doc.audioData) {
      throw ErrorHandling.NotFound('Không tìm thấy đoạn ghi âm.');
    }

    const patientId = this.extractId(doc.patient);
    const caregiverId = this.extractId(doc.caregiver);
    const isOwner =
      input.actorRole === 'ADMIN' ||
      actorUserId === patientId ||
      actorUserId === caregiverId;

    if (!isOwner) {
      throw ErrorHandling.Forbidden('Bạn không có quyền nghe đoạn ghi âm này.');
    }

    return {
      contentType: doc.audioContentType ?? 'audio/mp4',
      audioBase64: doc.audioData,
    };
  }

  async reactMessage(input: ReactDailyMessageInput) {
    const messageId = this.requireObjectId(input.messageId, 'messageId');
    const patientId = this.requireObjectId(input.patientId, 'patientId');

    const doc = await this.messageModel
      .findById(messageId)
      .populate('caregiver', 'fullName')
      .exec();

    if (!doc) {
      throw ErrorHandling.NotFound('Không tìm thấy thông điệp.');
    }
    if (this.extractId(doc.patient) !== patientId) {
      throw ErrorHandling.Forbidden('Bạn không thể tương tác với thông điệp này.');
    }

    const now = new Date();
    let changed = false;

    if ((input.acknowledge || input.heart === true) && !doc.acknowledgedAt) {
      doc.acknowledgedAt = now;
      changed = true;
    }

    if (input.heart === true && !doc.heartedAt) {
      doc.heartedAt = now;
      changed = true;
    } else if (input.heart === false && doc.heartedAt) {
      doc.heartedAt = null;
      changed = true;
    }

    if (changed) {
      await doc.save();
    }

    return this.serialize(doc);
  }

  async deleteMessage(input: {
    messageId: string;
    actorUserId: string;
    actorRole: string;
  }) {
    const messageId = this.requireObjectId(input.messageId, 'messageId');
    const actorUserId = this.requireObjectId(input.actorUserId, 'actorUserId');

    const doc = await this.messageModel.findById(messageId).exec();
    if (!doc) {
      throw ErrorHandling.NotFound('Không tìm thấy thông điệp.');
    }

    if (
      input.actorRole !== 'ADMIN' &&
      this.extractId(doc.caregiver) !== actorUserId
    ) {
      throw ErrorHandling.Forbidden('Bạn chỉ có thể xóa thông điệp do mình gửi.');
    }

    await this.messageModel.deleteOne({ _id: messageId }).exec();
    return { deleted: true, id: messageId };
  }

  private async requireActiveLink(patientId: string, caregiverId: string) {
    const link = await this.linkModel
      .exists({
        patient: patientId,
        caregiver: caregiverId,
        status: 'ACTIVE',
      })
      .exec();

    if (!link) {
      throw ErrorHandling.Forbidden(
        'Bạn chưa có liên kết đang hoạt động với bệnh nhân này.',
      );
    }
  }

  private normalizeTheme(value?: string): DailyMessageTheme {
    const upper = value?.trim().toUpperCase();
    if (upper && (DAILY_MESSAGE_THEMES as readonly string[]).includes(upper)) {
      return upper as DailyMessageTheme;
    }
    return 'BUTTER';
  }

  private extractId(ref: User | Types.ObjectId): string {
    if (ref instanceof Types.ObjectId) {
      return String(ref);
    }
    const maybeDoc = ref as unknown as { _id?: unknown };
    return maybeDoc?._id ? String(maybeDoc._id) : String(ref);
  }

  private serialize(doc: DailyMessageDocument, fallbackCaregiverName?: string) {
    const caregiverRef = doc.caregiver as unknown as {
      _id?: unknown;
      fullName?: string;
    };
    const caregiverId = this.extractId(doc.caregiver);
    const caregiverName =
      caregiverRef?.fullName ?? fallbackCaregiverName ?? 'Người thân';
    const id = String(doc._id);

    return {
      id,
      patientId: this.extractId(doc.patient),
      caregiverId,
      caregiverName,
      targetDate: doc.targetDate,
      text: doc.text ?? null,
      noteTheme: doc.noteTheme ?? 'BUTTER',
      hasAudio: doc.hasAudio === true,
      audioUrl: doc.hasAudio === true ? `/api/v1/daily-messages/${id}/audio` : null,
      audioDurationSec: doc.hasAudio === true ? (doc.audioDurationSec ?? null) : null,
      acknowledgedAt: doc.acknowledgedAt ?? null,
      heartedAt: doc.heartedAt ?? null,
      createdAt: doc.createdAt ?? null,
      updatedAt: doc.updatedAt ?? null,
    };
  }

  private requireObjectId(value: string | undefined, label: string): string {
    if (!value || !/^[0-9a-f]{24}$/i.test(value)) {
      throw ErrorHandling.BadRequest(`${label} must be a valid ObjectId`);
    }
    return value;
  }
}
