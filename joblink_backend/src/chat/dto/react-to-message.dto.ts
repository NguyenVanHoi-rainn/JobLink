import { IsIn } from 'class-validator';

export const CHAT_REACTION_EMOJIS = [
  '👍',
  '❤️',
  '😂',
  '😮',
  '🙏',
] as const;

export class ReactToMessageDto {
  @IsIn(CHAT_REACTION_EMOJIS)
  emoji: (typeof CHAT_REACTION_EMOJIS)[number];
}
