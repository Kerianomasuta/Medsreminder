import { ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsMongoId,
  IsNumber,
  IsOptional,
  Max,
  Min,
} from 'class-validator';

export class UpdateAlarmPreferenceDto {
  @ApiPropertyOptional({ example: '6abbd74f1a65898500954ec6' })
  @IsOptional()
  @IsMongoId()
  patientId?: string;

  @ApiPropertyOptional({
    enum: ['SYSTEM', 'PRESET', 'CUSTOM_LOCAL', 'CAREGIVER_VOICE'],
    default: 'SYSTEM',
  })
  @IsOptional()
  @IsIn(['SYSTEM', 'PRESET', 'CUSTOM_LOCAL', 'CAREGIVER_VOICE'])
  mode?: 'SYSTEM' | 'PRESET' | 'CUSTOM_LOCAL' | 'CAREGIVER_VOICE';

  @ApiPropertyOptional({
    enum: ['gentle_chime', 'warm_piano', 'morning_nature'],
  })
  @IsOptional()
  @IsIn(['gentle_chime', 'warm_piano', 'morning_nature'])
  presetId?: 'gentle_chime' | 'warm_piano' | 'morning_nature';

  @ApiPropertyOptional({ minimum: 0, maximum: 10, default: 5 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  @Max(10)
  fadeInSec?: number;

  @ApiPropertyOptional({ minimum: 0.1, maximum: 10 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0.1)
  @Max(10)
  voiceDurationSec?: number;

  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @Transform(({ value }) => {
    if (typeof value === 'boolean') return value;
    if (typeof value === 'string') return value.trim().toLowerCase() === 'true';
    return false;
  })
  @IsBoolean()
  clearVoice?: boolean;
}
