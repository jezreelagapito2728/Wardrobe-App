import { defineSecret } from "firebase-functions/params";
import { HttpsError, onCall } from "firebase-functions/v2/https";

const groqApiKey = defineSecret("GROQ_API_KEY");

const systemPrompt =
  "You are a friendly AI wardrobe assistant. Give practical, concise " +
  "outfit and styling advice based on the user's occasion, weather, " +
  "body type, budget and taste. Ask a short follow-up question if you " +
  "need more details.";

interface ChatMessage {
  role: "user" | "assistant";
  content: string;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function validateMessages(value: unknown): ChatMessage[] {
  if (!Array.isArray(value) || value.length === 0 || value.length > 20) {
    throw new HttpsError("invalid-argument", "Invalid conversation history.");
  }

  const messages = value.map((entry): ChatMessage => {
    if (!isRecord(entry)) {
      throw new HttpsError("invalid-argument", "Invalid conversation message.");
    }

    const role = entry.role;
    const content = entry.content;
    if (
      (role !== "user" && role !== "assistant") ||
      typeof content !== "string" ||
      content.trim().length === 0 ||
      content.length > 4000
    ) {
      throw new HttpsError("invalid-argument", "Invalid conversation message.");
    }

    return { role, content: content.trim() };
  });

  const totalCharacters = messages.reduce(
    (total, message) => total + message.content.length,
    0,
  );
  if (
    messages[messages.length - 1].role !== "user" ||
    totalCharacters > 12_000
  ) {
    throw new HttpsError(
      "invalid-argument",
      "The conversation is too long or missing a user message.",
    );
  }

  return messages;
}

export const chatWithWardrobeAI = onCall(
  {
    region: "us-central1",
    secrets: [groqApiKey],
    timeoutSeconds: 60,
    maxInstances: 5,
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError("unauthenticated", "Sign in to use AI chat.");
    }

    const messages = validateMessages(request.data?.messages);

    try {
      const response = await fetch(
        "https://api.groq.com/openai/v1/chat/completions",
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${groqApiKey.value()}`,
          },
          body: JSON.stringify({
            model: "llama-3.1-8b-instant",
            messages: [{ role: "system", content: systemPrompt }, ...messages],
            max_tokens: 1024,
            temperature: 0.7,
          }),
          signal: AbortSignal.timeout(55_000),
        },
      );

      if (response.status === 429) {
        throw new HttpsError(
          "resource-exhausted",
          "The AI provider rate limit was reached.",
        );
      }
      if (!response.ok) {
        throw new HttpsError("unavailable", "The AI provider request failed.");
      }

      const data: unknown = await response.json();
      if (!isRecord(data) || !Array.isArray(data.choices)) {
        throw new HttpsError(
          "unavailable",
          "The AI provider returned an invalid response.",
        );
      }

      const firstChoice = data.choices[0];
      if (!isRecord(firstChoice) || !isRecord(firstChoice.message)) {
        throw new HttpsError(
          "unavailable",
          "The AI provider returned an invalid response.",
        );
      }

      const reply = firstChoice.message.content;
      if (typeof reply !== "string" || reply.trim().length === 0) {
        throw new HttpsError(
          "unavailable",
          "The AI provider returned an empty response.",
        );
      }

      return { reply: reply.trim() };
    } catch (error) {
      if (error instanceof HttpsError) {
        throw error;
      }
      throw new HttpsError("unavailable", "AI chat is temporarily unavailable.");
    }
  },
);
