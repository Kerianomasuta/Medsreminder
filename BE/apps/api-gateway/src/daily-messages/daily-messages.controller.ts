import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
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
import {
  DailyMessagesService,
  type DailyMessageActor,
  type UploadedAudioFile,
} from './daily-messages.service.js';
import { CreateDailyMessageDto } from './dto/create-daily-message.dto.js';
import { ReactDailyMessageDto } from './dto/react-daily-message.dto.js';

@Controller('api/v1/daily-messages')
@ApiTags('Daily Messages')
@ApiCookieAuth('accessToken')
@UseGuards(JwtAuthGuard, RolesGuard)
@ApiUnauthorizedResponse({ description: 'Access token cookie is missing or expired.' })
@ApiForbiddenResponse({ description: 'Role or premium access is required.' })
export class DailyMessagesController {
  constructor(private readonly dailyMessagesService: DailyMessagesService) {}

  @Post()
  @Role(UserRole.CARE_GIVER, UserRole.ADMIN)
  @UseInterceptors(FileInterceptor('audio', { limits: { fileSize: 1024 * 1024 } }))
  @ApiConsumes('multipart/form-data', 'application/json')
  @ApiOperation({
    summary: 'Send or update today\'s daily sticky-note / 10s voice message for a linked patient',
    description: 'Requires an active Premium subscription (MONTH or YEAR) and an active link with the patient.',
  })
  @ApiOkResponse({ description: 'Daily message saved for today.' })
  @ApiBadRequestResponse({ description: 'Invalid payload, text > 240 chars, or audio > 10s.' })
  upsertToday(
    @Body() dto: CreateDailyMessageDto,
    @UploadedFile() audio: UploadedAudioFile | undefined,
    @Req() request: Request,
  ) {
    return this.dailyMessagesService.upsertToday(dto, audio, this.actor(request));
  }

  @Get('today')
  @Role(UserRole.PATIENT, UserRole.ADMIN)
  @ApiOperation({ summary: 'Get today\'s daily messages for the signed-in patient' })
  @ApiQuery({ name: 'patientId', required: false, description: 'Used only by ADMIN' })
  getToday(@Query('patientId') patientId: string | undefined, @Req() request: Request) {
    const user = this.actor(request);
    const targetPatientId = user.role === UserRole.ADMIN && patientId ? patientId : user.userId;
    return this.dailyMessagesService.getTodayForPatient(targetPatientId);
  }

  @Get('sent-today')
  @Role(UserRole.CARE_GIVER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Get the message sent today by the signed-in caregiver to a patient' })
  @ApiQuery({ name: 'patientId', required: true })
  getSentToday(@Query('patientId') patientId: string | undefined, @Req() request: Request) {
    if (!patientId) {
      throw new BadRequestException('patientId is required');
    }
    return this.dailyMessagesService.getSentTodayForCaregiver(patientId, this.actor(request));
  }

  @Get(':id/audio')
  @Role(UserRole.PATIENT, UserRole.CARE_GIVER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Stream the 10s voice note attached to a daily message' })
  @ApiNotFoundResponse({ description: 'Audio not found.' })
  async audio(
    @Param('id') id: string,
    @Req() request: Request,
    @Res({ passthrough: true }) response: Response,
  ) {
    const audio = await this.dailyMessagesService.getAudio(id, this.actor(request));
    const buffer = Buffer.from(audio.audioBase64, 'base64');
    response.setHeader('Content-Type', audio.contentType);
    response.setHeader('Content-Length', String(buffer.length));
    response.setHeader('X-Content-Type-Options', 'nosniff');
    response.setHeader('Cache-Control', 'private, no-store');
    return new StreamableFile(buffer);
  }

  @Patch(':id/react')
  @Role(UserRole.PATIENT)
  @ApiOperation({ summary: 'Mark today\'s message as acknowledged or hearted by the patient' })
  react(
    @Param('id') id: string,
    @Body() dto: ReactDailyMessageDto,
    @Req() request: Request,
  ) {
    return this.dailyMessagesService.react(id, dto, this.actor(request));
  }

  @Delete(':id')
  @Role(UserRole.CARE_GIVER, UserRole.ADMIN)
  @ApiOperation({ summary: 'Delete a daily message sent by the signed-in caregiver' })
  remove(@Param('id') id: string, @Req() request: Request) {
    return this.dailyMessagesService.remove(id, this.actor(request));
  }

  private actor(request: Request): DailyMessageActor {
    const user = (request as Request & { user: { userId: string; role: string } }).user;
    return {
      userId: String(user.userId),
      role: String(user.role),
    };
  }
}
