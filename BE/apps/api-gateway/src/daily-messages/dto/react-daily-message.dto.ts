import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsOptional } from 'class-validator';

export class ReactDailyMessageDto {
  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  acknowledge?: boolean;

  @ApiPropertyOptional({ default: true })
  @IsOptional()
  @IsBoolean()
  heart?: boolean;
}
