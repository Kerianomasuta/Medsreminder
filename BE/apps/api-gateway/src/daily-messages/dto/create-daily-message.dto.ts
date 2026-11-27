import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsBoolean,
  IsIn,
  IsMongoId,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export class CreateDailyMessageDto {
  @ApiProperty({ example: '6abbd74f1a65898500954ec6' })
  @IsMongoId()
  patientId!: string;

  @ApiPropertyOptional({ maxLength: 240 })
  @IsOptional()
  @IsString()
  @MaxLength(240)
  text?: string;

  @ApiPropertyOptional({ enum: ['BUTTER', 'ROSE', 'MINT'], default: 'BUTTER' })
  @IsOptional()
  @IsIn(['BUTTER', 'ROSE', 'MINT'])
  noteTheme?: 'BUTTER' | 'ROSE' | 'MINT';

  @ApiPropertyOptional({ minimum: 0.1, maximum: 10 })
  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0.1)
  @Max(10)
  audioDurationSec?: number;

  @ApiPropertyOptional({ default: false })
  @IsOptional()
  @Transform(({ value }) => {
    if (typeof value === 'boolean') return value;
    if (typeof value === 'string') return value.trim().toLowerCase() === 'true';
    return false;
  })
  @IsBoolean()
  clearAudio?: boolean;
}
