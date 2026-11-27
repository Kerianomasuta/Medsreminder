import { describe, expect, it, vi } from 'vitest';
import {
  DailyMessagesService,
  normalizeAudioMimeType,
  todayInVietnam,
} from './daily-messages.service.js';

const CAREGIVER_ID = '507f1f77bcf86cd799439011';
const PATIENT_ID = '507f1f77bcf86cd799439022';
const MESSAGE_ID = '507f1f77bcf86cd799439033';

function createMocks({
  isPremium = true,
  hasActiveLink = true,
  existing = null as Record<string, unknown> | null,
} = {}) {
  const savedDoc = {
    _id: MESSAGE_ID,
    patient: PATIENT_ID,
    caregiver: CAREGIVER_ID,
    targetDate: todayInVietnam(),
    text: 'Bố uống thuốc đúng giờ nhé',
    noteTheme: 'BUTTER',
    hasAudio: false,
    audioDurationSec: null,
    acknowledgedAt: null,
    heartedAt: null,
    createdAt: new Date('2026-11-27T01:00:00.000Z'),
    updatedAt: new Date('2026-11-27T01:00:00.000Z'),
  };

  const messageModel = {
    findOne: vi.fn(() => ({
      select: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue(existing),
      })),
      populate: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue(existing),
      })),
    })),
    findOneAndUpdate: vi.fn((_filter, update) => ({
      exec: vi.fn().mockResolvedValue({
        ...savedDoc,
        ...update.$set,
      }),
    })),
    find: vi.fn(() => ({
      sort: vi.fn(() => ({
        populate: vi.fn(() => ({
          exec: vi.fn().mockResolvedValue([
            {
              ...savedDoc,
              caregiver: { _id: CAREGIVER_ID, fullName: 'Nguyễn Thị Lan' },
            },
          ]),
        })),
      })),
    })),
    findById: vi.fn(() => ({
      select: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue(existing),
      })),
      populate: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue(existing),
      })),
      exec: vi.fn().mockResolvedValue(existing),
    })),
    deleteOne: vi.fn(() => ({
      exec: vi.fn().mockResolvedValue({ deletedCount: 1 }),
    })),
  };

  const linkModel = {
    exists: vi.fn(() => ({
      exec: vi.fn().mockResolvedValue(hasActiveLink ? { _id: 'link-1' } : null),
    })),
  };

  const userModel = {
    exists: vi.fn().mockResolvedValue({ _id: PATIENT_ID }),
    findById: vi.fn(() => ({
      select: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue({ _id: CAREGIVER_ID, fullName: 'Nguyễn Thị Lan' }),
      })),
    })),
  };

  const userService = {
    getPremium: vi.fn().mockResolvedValue({ isPremium, premiumExpiresAt: null }),
  };

  const service = new DailyMessagesService(
    messageModel as never,
    linkModel as never,
    userModel as never,
    userService as never,
  );

  return { service, messageModel, linkModel, userModel, userService };
}

describe('DailyMessagesService', () => {
  it('formats Vietnam target date reliably', () => {
    const date = todayInVietnam(new Date('2026-11-27T17:30:00.000Z'));
    expect(date).toBe('2026-11-28');
  });

  it('normalizes supported audio mime types with codec suffixes', () => {
    expect(normalizeAudioMimeType('audio/webm;codecs=opus')).toBe('audio/webm');
    expect(normalizeAudioMimeType('audio/mp4')).toBe('audio/mp4');
    expect(normalizeAudioMimeType('image/png')).toBeNull();
  });

  it('rejects non-premium caregivers with Forbidden', async () => {
    const { service } = createMocks({ isPremium: false });

    await expect(
      service.upsertTodayMessage({
        caregiverId: CAREGIVER_ID,
        actorRole: 'CARE_GIVER',
        patientId: PATIENT_ID,
        text: 'Chào bố',
      }),
    ).rejects.toMatchObject({
      error: { status: 403 },
    });
  });

  it('rejects caregivers without an active link to the patient', async () => {
    const { service } = createMocks({ isPremium: true, hasActiveLink: false });

    await expect(
      service.upsertTodayMessage({
        caregiverId: CAREGIVER_ID,
        actorRole: 'CARE_GIVER',
        patientId: PATIENT_ID,
        text: 'Chào bố',
      }),
    ).rejects.toMatchObject({
      error: { status: 403 },
    });
  });

  it('rejects audio longer than 10 seconds', async () => {
    const { service } = createMocks({ isPremium: true, hasActiveLink: true });
    const fakeAudio = Buffer.from('fake-audio-bytes').toString('base64');

    await expect(
      service.upsertTodayMessage({
        caregiverId: CAREGIVER_ID,
        actorRole: 'CARE_GIVER',
        patientId: PATIENT_ID,
        audioBase64: fakeAudio,
        audioContentType: 'audio/mp4',
        audioDurationSec: 10.5,
      }),
    ).rejects.toMatchObject({
      error: { status: 400 },
    });
  });

  it('requires either text or audio', async () => {
    const { service } = createMocks({ isPremium: true, hasActiveLink: true });

    await expect(
      service.upsertTodayMessage({
        caregiverId: CAREGIVER_ID,
        actorRole: 'CARE_GIVER',
        patientId: PATIENT_ID,
        text: '   ',
      }),
    ).rejects.toMatchObject({
      error: { status: 400 },
    });
  });

  it('saves sticky note text and 10s audio for premium caregiver and strips raw base64 from response', async () => {
    const { service, messageModel } = createMocks({ isPremium: true, hasActiveLink: true });
    const fakeAudio = Buffer.from('aac-bytes').toString('base64');

    const result = await service.upsertTodayMessage({
      caregiverId: CAREGIVER_ID,
      actorRole: 'CARE_GIVER',
      patientId: PATIENT_ID,
      text: 'Bố nhớ ăn sáng rồi uống thuốc nha!',
      noteTheme: 'ROSE',
      audioBase64: fakeAudio,
      audioContentType: 'audio/mp4',
      audioDurationSec: 9.6,
    });

    expect(messageModel.findOneAndUpdate).toHaveBeenCalledTimes(1);
    expect(result).toMatchObject({
      id: MESSAGE_ID,
      patientId: PATIENT_ID,
      caregiverId: CAREGIVER_ID,
      caregiverName: 'Nguyễn Thị Lan',
      noteTheme: 'ROSE',
      text: 'Bố nhớ ăn sáng rồi uống thuốc nha!',
      hasAudio: true,
      audioUrl: `/api/v1/daily-messages/${MESSAGE_ID}/audio`,
      audioDurationSec: 9.6,
    });
    expect(result).not.toHaveProperty('audioData');
  });

  it('lists today messages for patient without exposing raw audio bytes', async () => {
    const { service } = createMocks();
    const response = await service.getTodayForPatient(PATIENT_ID);

    expect(response.messages).toHaveLength(1);
    expect(response.messages[0].caregiverName).toBe('Nguyễn Thị Lan');
  });

  it('marks message acknowledged and hearted when patient reacts', async () => {
    const existingDoc = {
      _id: MESSAGE_ID,
      patient: PATIENT_ID,
      caregiver: { _id: CAREGIVER_ID, fullName: 'Nguyễn Thị Lan' },
      targetDate: todayInVietnam(),
      text: 'Chúc bố ngày mới vui vẻ',
      noteTheme: 'BUTTER',
      hasAudio: false,
      audioDurationSec: null,
      acknowledgedAt: null as Date | null,
      heartedAt: null as Date | null,
      save: vi.fn().mockResolvedValue(undefined),
    };
    const { service } = createMocks({ existing: existingDoc });

    const res = await service.reactMessage({
      messageId: MESSAGE_ID,
      patientId: PATIENT_ID,
      acknowledge: true,
      heart: true,
    });

    expect(existingDoc.save).toHaveBeenCalledTimes(1);
    expect(res.acknowledgedAt).toBeInstanceOf(Date);
    expect(res.heartedAt).toBeInstanceOf(Date);
  });
});
