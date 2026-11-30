// Gemini: hears the recorded voice directly (no separate speech-to-text), reads photos, parses text.
// Free tier for the MVP. Fallback chain: if a model is busy (503), rate-limited (429) or times out, the next is tried.
import { GoogleGenAI, Type } from "@google/genai";
import { log } from "./util.js";

export const GEMINI_ENABLED = !!process.env.GEMINI_API_KEY;
const ai = GEMINI_ENABLED ? new GoogleGenAI({ apiKey: process.env.GEMINI_API_KEY }) : null;
export const GEMINI_MODELS = (process.env.GEMINI_MODELS || "gemini-3.5-flash-lite,gemini-3.8-flash,gemini-3.7-flash")
  .split(",").map((s) => s.trim()).filter(Boolean);
const PER_MODEL_TIMEOUT_MS = Number(process.env.PER_MODEL_TIMEOUT_MS || 15000);

const entrySchema = (actionTypes) => ({
  type: Type.OBJECT,
  properties: {
    transcript: { type: Type.STRING, description: "What the shopkeeper said, verbatim, in the script they spoke. Empty for photos only." },
    readback: { type: Type.STRING },
    answer: { type: Type.STRING },
    follow_up: { type: Type.STRING },
    actions: {
      type: Type.ARRAY,
      items: {
        type: Type.OBJECT,
        properties: {
          type: { type: Type.STRING, enum: actionTypes },
          party: { type: Type.STRING },
          item: { type: Type.STRING },
          qty: { type: Type.NUMBER },
          unit: { type: Type.STRING },
          amount: { type: Type.NUMBER },
          due_date: { type: Type.STRING },
          note: { type: Type.STRING },
          confidence: { type: Type.NUMBER },
          needs_review: { type: Type.BOOLEAN },
          rate: { type: Type.NUMBER, description: "add_order: price per unit, else 0" },
          gstin: { type: Type.STRING, description: "add_purchase from a bill photo: supplier GSTIN, else empty" },
          invoice_no: { type: Type.STRING },
          taxable: { type: Type.NUMBER, description: "add_purchase: value before GST" },
          tax: { type: Type.NUMBER, description: "add_purchase: total GST on the bill" },
        },
        required: ["type", "party", "amount", "confidence", "needs_review"],
      },
    },
  },
  required: ["transcript", "readback", "follow_up", "actions"],
});

/** parts: Gemini content parts. Returns { parsed, model }. */
export async function geminiParse({ system, parts, actionTypes }) {
  let lastErr;
  // The first model gets one retry after a short pause when Google rate-limits (429).
  const attempts = GEMINI_MODELS.flatMap((m, i) => (i === 0 ? [m, m] : [m]));
  for (const [i, model] of attempts.entries()) {
    if (i === 1 && !/429|RESOURCE_EXHAUSTED/.test(String(lastErr?.message || ""))) continue;
    if (i === 1) await new Promise((r) => setTimeout(r, 2000));
    try {
      const result = await ai.models.generateContent({
        model,
        contents: [{ role: "user", parts }],
        config: {
          systemInstruction: system,
          responseMimeType: "application/json",
          responseSchema: entrySchema(actionTypes),
          temperature: 0.1,
          httpOptions: { timeout: PER_MODEL_TIMEOUT_MS },
          ...(model.includes("lite") ? {} : { thinkingConfig: { thinkingLevel: "low" } }),
        },
      });
      return { parsed: JSON.parse(result.text), model };
    } catch (err) {
      lastErr = err;
      log("warn", "gemini model failed, trying next", { model, err: String(err?.message || err).slice(0, 200) });
    }
  }
  throw lastErr;
}
