import { describe, expect, it, vi } from 'vitest';
import { AlarmPreferencesService } from './alarm-preferences.service.js';

const PATIENT_ID = '507f1f77bcf86cd799439022';
const CAREGIVER_ID = '507f1f77bcf86cd799439011';

function createMocks({
  patientIsPremium = false,
  linkedCaregiverPremium = false,
  caregiverExpiresAt = null as Date | null,
  hasActiveLink = true,
  existing = null as Record<string, unknown> | null,
} = {}) {
  const preferenceModel = {
    findOne: vi.fn(() => ({
      populate: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue(existing),
      })),
      select: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue(existing),
      })),
    })),
    findOneAndUpdate: vi.fn((_filter, update) => ({
      exec: vi.fn().mockResolvedValue({
        patient: PATIENT_ID,
        ...update.$set,
        updatedAt: new Date('2026-11-27T01:00:00.000Z'),
      }),
    })),
  };

  const linkModel = {
    exists: vi.fn(() => ({
      exec: vi.fn().mockResolvedValue(hasActiveLink ? { _id: 'link-1' } : null),
    })),
    find: vi.fn(() => ({
      populate: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue(
          hasActiveLink
            ? [
                {
                  caregiver: {
                    _id: CAREGIVER_ID,
                    role: 'CARE_GIVER',
                    isPremium: linkedCaregiverPremium,
                    premiumExpiresAt: caregiverExpiresAt,
                  },
                },
              ]
            : [],
        ),
      })),
    })),
  };

  const userModel = {
    exists: vi.fn().mockResolvedValue({ _id: PATIENT_ID }),
    findById: vi.fn(() => ({
      select: vi.fn(() => ({
        exec: vi.fn().mockResolvedValue({
          _id: CAREGIVER_ID,
          fullName: 'Con gái Lan',
        }),
      })),
    })),
  };

  const userService = {
    getPremium: vi.fn().mockResolvedValue({
      isPremium: patientIsPremium,
      premiumExpiresAt: null,
    }),
  };

  const service = new AlarmPreferencesService(
    preferenceModel as never,
    linkModel as never,
    userModel as never,
    userService as never,
  );

  return { service, preferenceModel };
}

describe('AlarmPreferencesService', () => {
  it('unlocks VIP alarm customization for a free patient when linked caregiver is VIP', async () => {
    const { service } = createMocks({
      patientIsPremium: false,
      linkedCaregiverPremium: true,
      caregiverExpiresAt: new Date('2027-01-01T00:00:00.000Z'),
    });

    const pref = await service.getPreference({
      actorUserId: PATIENT_ID,
      actorRole: 'PATIENT',
    });

    expect(pref.vipUnlocked).toBe(true);
    expect(pref.mode).toBe('SYSTEM');
  });

  it('rejects custom preset when neither patient nor linked caregiver is VIP', async () => {
    const { service } = createMocks({
      patientIsPremium: false,
      linkedCaregiverPremium: false,
    });

    await expect(
      service.updatePreference({
        actorUserId: PATIENT_ID,
        actorRole: 'PATIENT',
        mode: 'PRESET',
        presetId: 'gentle_chime',
        fadeInSec: 5,
      }),
    ).rejects.toMatchObject({
      error: { status: 403 },
    });
  });

  it('allows patient inherited VIP to select preset ringtone with 5s fade-in', async () => {
    const { service, preferenceModel } = createMocks({
      patientIsPremium: false,
      linkedCaregiverPremium: true,
    });

    const updated = await service.updatePreference({
      actorUserId: PATIENT_ID,
      actorRole: 'PATIENT',
      mode: 'PRESET',
      presetId: 'warm_piano',
      fadeInSec: 5,
    });

    expect(preferenceModel.findOneAndUpdate).toHaveBeenCalledTimes(1);
    expect(updated).toMatchObject({
      patientId: PATIENT_ID,
      mode: 'PRESET',
      presetId: 'warm_piano',
      fadeInSec: 5,
      vipUnlocked: true,
    });
  });

  it('allows linked VIP caregiver to upload a <= 10s voice ringtone for patient', async () => {
    const { service } = createMocks({
      patientIsPremium: false,
      linkedCaregiverPremium: true,
    });
    const fakeAudio = Buffer.from('voice-ringtone').toString('base64');

    const updated = await service.updatePreference({
      patientId: PATIENT_ID,
      actorUserId: CAREGIVER_ID,
      actorRole: 'CARE_GIVER',
      mode: 'CAREGIVER_VOICE',
      fadeInSec: 5,
      voiceBase64: fakeAudio,
      voiceContentType: 'audio/mp4',
      voiceDurationSec: 8.5,
    });

    expect(updated).toMatchObject({
      mode: 'CAREGIVER_VOICE',
      hasVoiceAudio: true,
      voiceDurationSec: 8.5,
      voiceUrl: `/api/v1/alarm-preferences/voice?patientId=${PATIENT_ID}`,
      vipUnlocked: true,
    });
  });

  it('rejects caregiver voice longer than 10 seconds', async () => {
    const { service } = createMocks({
      linkedCaregiverPremium: true,
    });
    const fakeAudio = Buffer.from('voice-ringtone').toString('base64');

    await expect(
      service.updatePreference({
        patientId: PATIENT_ID,
        actorUserId: CAREGIVER_ID,
        actorRole: 'CARE_GIVER',
        mode: 'CAREGIVER_VOICE',
        fadeInSec: 5,
        voiceBase64: fakeAudio,
        voiceContentType: 'audio/mp4',
        voiceDurationSec: 12,
      }),
    ).rejects.toMatchObject({
      error: { status: 400 },
    });
  });
});
