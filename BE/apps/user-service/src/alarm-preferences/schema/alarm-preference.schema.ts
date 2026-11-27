import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { HydratedDocument, Types } from 'mongoose';
import { User } from '../../users/schema/user.schema.js';

export type AlarmPreferenceDocument = HydratedDocument<AlarmPreference>;

export const ALARM_SOUND_MODES = [
  'SYSTEM',
  'PRESET',
  'CUSTOM_LOCAL',
  'CAREGIVER_VOICE',
] as const;
export type AlarmSoundMode = (typeof ALARM_SOUND_MODES)[number];

export const ALARM_PRESET_IDS = [
  'gentle_chime',
  'warm_piano',
  'morning_nature',
] as const;
export type AlarmPresetId = (typeof ALARM_PRESET_IDS)[number];

@Schema({ timestamps: true })
export class AlarmPreference {
  @Prop({
    type: Types.ObjectId,
    ref: 'User',
    required: true,
    unique: true,
    index: true,
  })
  patient: User | Types.ObjectId;

  @Prop({
    type: String,
    enum: ALARM_SOUND_MODES,
    default: 'SYSTEM',
  })
  mode: AlarmSoundMode;

  @Prop({
    type: String,
    enum: ALARM_PRESET_IDS,
    default: null,
  })
  presetId?: AlarmPresetId | null;

  @Prop({ type: Number, min: 0, max: 10, default: 5 })
  fadeInSec: number;

  @Prop({ type: String, select: false, default: null })
  voiceData?: string | null;

  @Prop({ type: String, select: false, default: null })
  voiceContentType?: string | null;

  @Prop({ type: Number, min: 0.1, max: 10, default: null })
  voiceDurationSec?: number | null;

  @Prop({ type: Boolean, default: false })
  hasVoiceAudio: boolean;

  @Prop({ type: Date, default: null })
  voiceUpdatedAt?: Date | null;

  @Prop({ type: Types.ObjectId, ref: 'User', default: null })
  updatedBy?: User | Types.ObjectId | null;

  @Prop({ type: String, default: null })
  updatedByRole?: string | null;

  createdAt?: Date;
  updatedAt?: Date;
}

export const AlarmPreferenceSchema = SchemaFactory.createForClass(AlarmPreference);
