import { Controller } from '@nestjs/common';
import { MessagePattern, Payload } from '@nestjs/microservices';
import {
  AlarmPreferencesService,
  type GetAlarmPreferenceInput,
  type UpdateAlarmPreferenceInput,
} from './alarm-preferences.service.js';

@Controller()
export class AlarmPreferencesController {
  constructor(private readonly alarmPreferencesService: AlarmPreferencesService) {}

  @MessagePattern({ cmd: 'get_alarm_preference' })
  getPreference(@Payload() payload: GetAlarmPreferenceInput) {
    return this.alarmPreferencesService.getPreference(payload);
  }

  @MessagePattern({ cmd: 'update_alarm_preference' })
  updatePreference(@Payload() payload: UpdateAlarmPreferenceInput) {
    return this.alarmPreferencesService.updatePreference(payload);
  }

  @MessagePattern({ cmd: 'get_alarm_voice_audio' })
  getVoiceAudio(@Payload() payload: GetAlarmPreferenceInput) {
    return this.alarmPreferencesService.getVoiceAudio(payload);
  }
}
