import { Module } from '@nestjs/common';

import { JobsModule } from '../jobs/jobs.module.js';
import { AssistantController } from './assistant.controller.js';
import { AssistantService } from './assistant.service.js';
import { CandidateMatchingService } from './candidate-matching.service.js';

@Module({
  imports: [JobsModule],
  controllers: [AssistantController],
  providers: [CandidateMatchingService, AssistantService],
  exports: [CandidateMatchingService, AssistantService],
})
export class AiModule {}