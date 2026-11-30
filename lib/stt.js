// Accurate voice mode: Sarvam Saaras speech-to-text, built for Indian languages and code-mixed speech.
// Docs: https://docs.sarvam.ai/api-reference-docs/speech-to-text/transcribe
export const STT_ENABLED = !!process.env.SARVAM_API_KEY;
const MODEL = process.env.SARVAM_STT_MODEL || "saaras:v4";
const LANGS = { hi: "hi-IN", bn: "bn-IN", mr: "mr-IN", ne: "ne-IN", en: "en-IN" };

export class SttError extends Error {
  constructor(message, status) { super(message); this.status = status; }
}

/** audio: { mimeType, data (base64) }. keyterms: names/items that help recognition. */
export async function transcribe({ audio, lang, keyterms = [] }) {
  const bytes = Buffer.from(audio.data, "base64");
  const form = new FormData();
  const ext = /wav/.test(audio.mimeType) ? "wav" : /webm/.test(audio.mimeType) ? "webm" : /ogg/.test(audio.mimeType) ? "ogg" : /mp4|m4a|aac/.test(audio.mimeType) ? "m4a" : "wav";
  form.append("file", new Blob([bytes], { type: audio.mimeType || "audio/wav" }), `entry.${ext}`);
  form.append("model", MODEL);
  form.append("mode", "codemix"); // keeps "Verma ji ko 2 litre tel" as spoken, English words in English
  form.append("language_code", LANGS[lang] || "unknown");
  const terms = [...new Set(keyterms.map((k) => String(k).trim()).filter((k) => k && k.length <= 60))].slice(0, 50);
  if (terms.length) form.append("keyterms", JSON.stringify(terms));
  const r = await fetch("https://api.sarvam.ai/speech-to-text", {
    method: "POST",
    headers: { "api-subscription-key": process.env.SARVAM_API_KEY },
    body: form,
    signal: AbortSignal.timeout(20000),
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) {
    const code = j?.error?.code || r.status;
    if (r.status === 402) throw new SttError("Accurate voice credits are over. Using phone voice.", 402);
    if (r.status === 429) throw new SttError("Too many voice requests. Try again in a minute.", 429);
    throw new SttError(`Voice service error (${code})`, 502);
  }
  return { transcript: String(j.transcript || "").trim(), language_code: j.language_code || null };
}
