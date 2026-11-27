import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { HydratedDocument, Types } from 'mongoose';
import { User } from '../../users/schema/user.schema.js';

export type DailyMessageDocument = HydratedDocument<DailyMessage>;

export const DAILY_MESSAGE_THEMES = ['BUTTER', 'ROSE', 'MINT'] as const;
export type DailyMessageTheme = (typeof DAILY_MESSAGE_THEMES)[number];

@Schema({ timestamps: true })
export class DailyMessage {
  @Prop({
    type: Types.ObjectId,
    ref: 'User',
    required: true,
    index: true,
  })
  patient: User | Types.ObjectId;

  @Prop({
    type: Types.ObjectId,
    ref: 'User',
    required: true,
    index: true,
  })
  caregiver: User | Types.ObjectId;

  @Prop({
    type: String,
    required: true,
    index: true,
  })
  targetDate: string;

  @Prop({ type: String, trim: true, maxlength: 240, default: null })
  text?: string | null;

  @Prop({
    type: String,
    enum: DAILY_MESSAGE_THEMES,
    default: 'BUTTER',
  })
  noteTheme: DailyMessageTheme;

  @Prop({ type: String, select: false, default: null })
  audioData?: string | null;

  @Prop({ type: String, select: false, default: null })
  audioContentType?: string | null;

  @Prop({ type: Number, min: 0.1, max: 10, default: null })
  audioDurationSec?: number | null;

  @Prop({ type: Boolean, default: false })
  hasAudio: boolean;

  @Prop({ type: Date, default: null })
  acknowledgedAt?: Date | null;

  @Prop({ type: Date, default: null })
  heartedAt?: Date | null;

  createdAt?: Date;
  updatedAt?: Date;
}

export const DailyMessageSchema = SchemaFactory.createForClass(DailyMessage);

DailyMessageSchema.index({ patient: 1, caregiver: 1, targetDate: 1 }, { unique: true });
