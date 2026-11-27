import {
  Body,
  Controller,
  Get,
  Put,
  Query,
  Req,
  Res,
  StreamableFile,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import {
  ApiBadRequestResponse,
  ApiConsumes,
  ApiCookieAuth,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiQuery,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import type { Request, Response } from 'express';
import { Role, UserRole } from '../auth/guards/authorizedByRoles/roles.decorator.js';
import { RolesGuard } from '../auth/guards/authorizedByRoles/roles.guard.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guards.js';
import type { UploadedAudioFile } from '../common/audio-file.js';
import {
  AlarmPreferencesService,
  type AlarmActor,
} from './alarm-preferences.service.js';
import { UpdateAlarmPreferenceDto } from './dto/update-alarm-preference.dto.js';

@Controller('api/v1/alarm-preferences')
@ApiTags('Alarm Preferences')
@ApiCookieAuth('accessToken')
@UseGuards(JwtAuthGuard, RolesGuard)
@ApiUnauthorizedResponse({ description: 'Access token cookie is missing or expired.' })
@ApiForbiddenResponse({ description: 'Premium access or valid patient link is required.' })
export class AlarmPreferencesController {
  constructor(private readonly alarmPreferencesService: AlarmPreferencesService) {}

  @Get()
  @Role(UserRole.PATIENT, UserRole.CARE_GIVER, UserRole.ADMIN)
  @ApiOperation({
    summary: 'Get medication alarm ringtone preferences and VIP unlock status',
  })
  @ApiQuery({ name: 'patientId', required: false })
  @ApiOkResponse({ description: 'Current alarm sound preference and vipUnlocked flag.' })
  getPreference(@Query('patientId') patientId: string | undefined, @Req() request: Request) {
    return this.alarmPreferencesService.getPreference(patientId, this.actor(request));
  }

  @Put()
  @Role(UserRole.PATIENT, UserRole.CARE_GIVER, UserRole.ADMIN)
  @UseInterceptors(FileInterceptor('audio', { limits: { fileSize: 1024 * 1024 } }))
  @ApiConsumes('multipart/form-data', 'application/json')
  @ApiOperation({
    summary: 'Update medication alarm sound preference (Premium for preset/custom/voice)',
  })
  @ApiBadRequestResponse({ description: 'Invalid mode, presetId, fadeInSec, or voice audio > 10s.' })
  updatePreference(
    @Body() dto: UpdateAlarmPreferenceDto,
    @UploadedFile() audio: UploadedAudioFile | undefined,
    @Req() request: Request,
  ) {
    return this.alarmPreferencesService.updatePreference(dto, audio, this.actor(request));
  }

  @Get('voice')
  @Role(UserRole.PATIENT, UserRole.CARE_GIVER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Download custom 10s family voice ringtone bytes' })
  @ApiQuery({ name: 'patientId', required: false })
  @ApiNotFoundResponse({ description: 'Voice ringtone not found.' })
  async voice(
    @Query('patientId') patientId: string | undefined,
    @Req() request: Request,
    @Res({ passthrough: true }) response: Response,
  ) {
    const audio = await this.alarmPreferencesService.getVoiceAudio(
      patientId,
      this.actor(request),
    );
    const buffer = Buffer.from(audio.voiceBase64, 'base64');
    response.setHeader('Content-Type', audio.contentType);
    response.setHeader('Content-Length', String(buffer.length));
    response.setHeader('X-Content-Type-Options', 'nosniff');
    response.setHeader('Cache-Control', 'private, no-store');
    return new StreamableFile(buffer);
  }

  private actor(request: Request): AlarmActor {
    const user = (request as Request & { user: { userId: string; role: string } }).user;
    return {
      userId: String(user.userId),
      role: String(user.role),
    };
  }
}
