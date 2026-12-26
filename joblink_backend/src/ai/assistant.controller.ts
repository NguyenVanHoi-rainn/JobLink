import { Body, Controller, Post } from '@nestjs/common';

import {
  AssistantChatDto,
  AssistantService,
} from './assistant.service.js';

@Controller('ai/assistant')
export class AssistantController {
  constructor(private readonly assistantService: AssistantService) {}

  @Post('chat')
  chat(@Body() dto: AssistantChatDto) {
    return this.assistantService.chat(dto);
  }
}