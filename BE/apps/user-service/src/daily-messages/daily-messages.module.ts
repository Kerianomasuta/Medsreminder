import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import {
  PatientCaregiverLink,
  PatientCaregiverLinkSchema,
} from '../users/schema/patient-caregiver-link.schema.js';
import { User, UserSchema } from '../users/schema/user.schema.js';
import { UserModule } from '../users/user.module.js';
import { DailyMessagesController } from './daily-messages.controller.js';
import { DailyMessagesService } from './daily-messages.service.js';
import { DailyMessage, DailyMessageSchema } from './schema/daily-message.schema.js';

@Module({
  imports: [
    MongooseModule.forFeature([
      { name: DailyMessage.name, schema: DailyMessageSchema },
      { name: PatientCaregiverLink.name, schema: PatientCaregiverLinkSchema },
      { name: User.name, schema: UserSchema },
    ]),
    UserModule,
  ],
  controllers: [DailyMessagesController],
  providers: [DailyMessagesService],
})
export class DailyMessagesModule {}
