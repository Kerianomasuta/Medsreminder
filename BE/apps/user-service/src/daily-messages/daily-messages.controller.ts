import { Controller } from '@nestjs/common';
import { MessagePattern, Payload } from '@nestjs/microservices';
import {
  DailyMessagesService,
  type ReactDailyMessageInput,
  type UpsertDailyMessageInput,
} from './daily-messages.service.js';

@Controller()
export class DailyMessagesController {
  constructor(private readonly dailyMessagesService: DailyMessagesService) {}

  @MessagePattern({ cmd: 'upsert_daily_message' })
  upsert(@Payload() payload: UpsertDailyMessageInput) {
    return this.dailyMessagesService.upsertTodayMessage(payload);
  }

  @MessagePattern({ cmd: 'get_patient_daily_messages_today' })
  getTodayForPatient(@Payload() payload: { patientId: string }) {
    return this.dailyMessagesService.getTodayForPatient(payload?.patientId);
  }

  @MessagePattern({ cmd: 'get_caregiver_daily_message_today' })
  getSentToday(
    @Payload()
    payload: { caregiverId: string; actorRole: string; patientId: string },
  ) {
    return this.dailyMessagesService.getSentTodayForCaregiver(payload);
  }

  @MessagePattern({ cmd: 'get_daily_message_audio' })
  getAudio(
    @Payload()
    payload: { messageId: string; actorUserId: string; actorRole: string },
  ) {
    return this.dailyMessagesService.getAudio(payload);
  }

  @MessagePattern({ cmd: 'react_daily_message' })
  react(@Payload() payload: ReactDailyMessageInput) {
    return this.dailyMessagesService.reactMessage(payload);
  }

  @MessagePattern({ cmd: 'delete_daily_message' })
  remove(
    @Payload()
    payload: { messageId: string; actorUserId: string; actorRole: string },
  ) {
    return this.dailyMessagesService.deleteMessage(payload);
  }
}
