import { supportBotChatMessages, supportBotSystemPrompt, type SupportBotTurn } from './supportBotKnowledge.js';
import { isSupportBotAnswer, type SupportBotAnswer, type SupportBotProvider } from './supportBotProvider.js';

type FetchImpl = typeof fetch;
type GeminiContent = { role: 'user' | 'model'; parts: { text: string }[] };

// Gemini fills exactly this shape, so a reply never arrives as loose text.
const answerSchema = {
  type: 'OBJECT',
  properties: { reply: { type: 'STRING' }, handoff: { type: 'BOOLEAN' } },
  required: ['reply', 'handoff']
};
// Some variety keeps Dot from sounding like a form letter; the facts still
// come only from the prompt.
const temperature = 0.6;
// Thai needs more tokens than English for the same 1000-character reply.
const maxOutputTokens = 1024;

/**
 * The chat as Gemini expects it: member turns are the user, Dot and team turns
 * the model (team replies marked, as for OpenAI). Turns in a row from one side
 * are joined, and a chat window that opens on a model turn gets a short user
 * marker first, because Gemini wants the conversation to start with the user.
 */
export const supportBotGeminiContents = (conversation: SupportBotTurn[]): GeminiContent[] => {
  const contents: GeminiContent[] = [];
  for (const message of supportBotChatMessages(conversation)) {
    const role = message.role === 'user' ? 'user' : 'model';
    const last = contents.at(-1);
    if (last?.role === role) last.parts[0].text += `\n${message.content}`;
    else contents.push({ role, parts: [{ text: message.content }] });
  }
  if (contents[0]?.role === 'model') contents.unshift({ role: 'user', parts: [{ text: '(earlier messages not shown)' }] });
  return contents;
};

// Thinking parts, if a model adds them, are not the answer.
const readAnswer = (payload: unknown): SupportBotAnswer => {
  const parts = (payload as { candidates?: { content?: { parts?: { text?: unknown; thought?: unknown }[] } }[] })
    ?.candidates?.[0]?.content?.parts ?? [];
  const text = parts.filter(part => part.thought !== true && typeof part.text === 'string').map(part => part.text).join('');
  const answer: unknown = text ? JSON.parse(text) : undefined;
  if (!isSupportBotAnswer(answer)) throw new Error('Gemini support bot response was not a reply');
  return answer;
};

/**
 * Dot backed by Gemini. Like the OpenAI provider it has no tools and only
 * writes text from the prompt. The key goes in a header, never the URL. When
 * the main model fails, times out or answers in the wrong shape, the backup
 * model gets the rest of the time once; any remaining problem throws, and the
 * caller hands off to the team.
 */
export const createGeminiSupportBotProvider = ({
  apiKey, model, fallbackModel, fetchImpl = fetch, timeoutMs = 20_000, mainTimeoutMs = 12_000, now = Date.now
}: {
  apiKey: string; model: string; fallbackModel?: string; fetchImpl?: FetchImpl;
  timeoutMs?: number; mainTimeoutMs?: number; now?: () => number;
}): SupportBotProvider => ({
  kind: 'gemini',
  answer: async ({ conversation, context }) => {
    const body = JSON.stringify({
      systemInstruction: { parts: [{ text: supportBotSystemPrompt(context) }] },
      contents: supportBotGeminiContents(conversation),
      generationConfig: { temperature, maxOutputTokens, responseMimeType: 'application/json', responseSchema: answerSchema }
    });
    const ask = async (candidate: string, ms: number) => {
      const response = await fetchImpl(
        `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(candidate)}:generateContent`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json', 'x-goog-api-key': apiKey },
          body,
          signal: AbortSignal.timeout(ms)
        });
      if (!response.ok) throw new Error(`Gemini support bot request failed with ${response.status}`);
      return readAnswer(await response.json());
    };
    if (!fallbackModel) return ask(model, timeoutMs);
    const deadline = now() + timeoutMs;
    try {
      return await ask(model, Math.min(mainTimeoutMs, timeoutMs));
    } catch (error) {
      const left = deadline - now();
      // Too little time left for a useful second try.
      if (left < 2_000) throw error;
      return ask(fallbackModel, left);
    }
  }
});
