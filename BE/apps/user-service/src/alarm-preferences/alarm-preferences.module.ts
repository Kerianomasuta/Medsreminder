import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import {
  PatientCaregiverLink,
  PatientCaregiverLinkSchema,
} from '../users/schema/patient-caregiver-link.schema.js';
import { User, UserSchema } from '../users/schema/user.schema.js';
import { UserModule } from '../users/user.module.js';
import { AlarmPreferencesController } from './alarm-preferences.controller.js';
import { AlarmPreferencesService } from './alarm-preferences.service.js';
import {
  AlarmPreference,
  AlarmPreferenceSchema,
} from './schema/alarm-preference.schema.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: AlarmPreference.name, schema: AlarmPreferenceSchema },
      { name: PatientCaregiverLink.name, schema: PatientCaregiverLinkSchema },
      { name: User.name, schema: UserSchema },
    ]),
    UserModule,
  ],
  controllers: [AlarmPreferencesController],
  providers: [AlarmPreferencesService],
})
export class AlarmPreferencesModule {}
