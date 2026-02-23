/* eslint-disable max-len */
import { onCall, CallableRequest } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { defineSecret, defineString } from "firebase-functions/params";
import * as admin from "firebase-admin";
import * as crypto from "crypto";

admin.initializeApp();

// ---- Params & Secrets (set via CLI) ----
const REGION = defineString("REGION", { default: "europe-west1" });

// Provider: OpenAI (required to start; you can add Mistral/DeepSeek similarly)
const OPENAI_KEY = defineSecret("OPENAI_KEY");
const OPENAI_BASEURL = defineString("OPENAI_BASEURL", {
  default: "https://api.openai.com/v1",
});
const OPENAI_MODELS = defineString("OPENAI_MODELS", {
  default: "gpt-4o-mini,gpt-4o,gpt-5",
});

// (Optional) Add more providers later:
const MISTRAL_KEY = defineSecret("MISTRAL_KEY");
const MISTRAL_BASEURL = defineString("MISTRAL_BASEURL", { default: "https://api.mistral.ai/v1" });
const MISTRAL_MODELS = defineString("MISTRAL_MODELS", { default: "mistral-small-latest,mistral-large-latest" });

type Provider = "openai"; // extend to 'mistral' | 'deepseek' when you wire them

const db = admin.firestore();

function parseJsonSafe(s: string): any {
  try {
    return JSON.parse(s);
  } catch (_) {
    const m = s.match(/\{[\s\S]*\}/);
    if (m) {
      try {
        return JSON.parse(m[0]);
      } catch { /* ignore */ }
    }
  }
  throw new Error("Model did not return valid JSON");
}

interface ReqData {
  text?: string;
  sourceLang?: string;
  targetLang?: string;
  provider?: Provider;
  model?: string;
  temperature?: number;
  jsonMode?: boolean;
  dialect?: { enabled?: boolean; name?: string };
}

export const translateOrFetch = onCall(
  {
    region: REGION.value(),
    secrets: [OPENAI_KEY], // add more secrets here when you enable other providers
    invoker: "public", // or restrict to auth if you prefer: ["serviceAccount:<PROJECT_ID>@appspot.gserviceaccount.com"]
    cors: true,
  },
  async (req: CallableRequest<ReqData>) => {
    const uid = req.auth?.uid;
    if (!uid) {
      logger.warn("Unauthenticated request");
      throw new Error("unauthenticated");
    }

    const text = String(req.data?.text ?? "").trim();
    if (!text) throw new Error("invalid-argument: Missing text");

    // Load user settings to get defaults
    const userDoc = await db.collection("users").doc(uid).get();
    const settings = (userDoc.data()?.settings ?? {}) as Record<string, any>;

    const source = String(
      req.data?.sourceLang ?? settings.defaultSource ?? "fr",
    );
    const target = String(
      req.data?.targetLang ?? settings.defaultTarget ?? "ar",
    );

    const provider = (req.data?.provider ?? settings.provider ?? "openai") as Provider;

    // Currently only OpenAI wired. Add switch when you add others.
    if (provider !== "openai") {
      throw new Error(`invalid-argument: Unsupported provider ${provider}`);
    }

    const openaiKey = OPENAI_KEY.value();
    if (!openaiKey) {
      logger.error("Missing OPENAI_KEY secret");
      throw new Error("failed-precondition: Missing OPENAI_KEY");
    }
    const baseURL = OPENAI_BASEURL.value();
    const allowedModels = OPENAI_MODELS.value().split(",").map((s) => s.trim());

    const model = String(
      req.data?.model ?? settings.model ?? allowedModels[0],
    );
    if (!allowedModels.includes(model)) {
      throw new Error(`invalid-argument: Model not allowed: ${model}`);
    }

    const temperature =
      typeof req.data?.temperature === "number"
        ? req.data!.temperature
        : typeof settings.temperature === "number"
        ? settings.temperature
        : 0.1;

    const jsonMode = Boolean(req.data?.jsonMode ?? settings.jsonMode ?? true);
    const dialectEnabled = Boolean(
      req.data?.dialect?.enabled ?? settings?.dialect?.enabled ?? true,
    );
    const dialectName = String(
      req.data?.dialect?.name ?? settings?.dialect?.name ?? "palestinian",
    );

    // Idempotent key so we don't re-translate the exact same thing/settings
    const normalizedKey = crypto
      .createHash("sha256")
      .update(
        [
          text,
          source,
          target,
          jsonMode ? "json" : "",
          dialectEnabled ? dialectName : "",
        ]
          .map((s) => s.trim().toLowerCase())
          .join("|"),
      )
      .digest("hex");

    // Check cache for this user
    const hit = await db
      .collection("vocab_entries")
      .where("userId", "==", uid)
      .where("normalizedKey", "==", normalizedKey)
      .limit(1)
      .get();

    if (!hit.empty) {
      logger.info("Cache hit", { uid, normalizedKey });
      return { id: hit.docs[0].id, ...hit.docs[0].data(), cached: true };
    }

    // Prompting
    const system = jsonMode
      ? "You are a translation engine. Respond ONLY with valid minified JSON as per schema."
      : "You are a translation engine. Output only the translation.";

    const schema = {
      translation: {
        msa: "string",
        dialect: { name: "string", text: "string" },
        transliteration: "string",
      },
      notes: "string",
    };

    const userPrompt = jsonMode
      ? [
          `Translate from ${source} to ${target}: "${text}"`,
          dialectEnabled
            ? `Also include a dialect version: ${dialectName}.`
            : "No dialect needed.",
          `Write the "notes" field in ${source} language.`,
          "Return ONLY a JSON object with fields exactly as:",
          JSON.stringify(schema),
        ].join("\n")
      : `Translate from ${source} to ${target}: ${text}`;

    // Call OpenAI (chat.completions)
    const url = `${baseURL.replace(/\/+$/, "")}/chat/completions`;
    const resp = await fetch(url, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${openaiKey}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model,
        messages: [
          { role: "system", content: system },
          { role: "user", content: userPrompt },
        ],
        temperature,
      }),
    });

    if (!resp.ok) {
      const t = await resp.text().catch(() => "");
      logger.error("LLM error", { status: resp.status, t });
      throw new Error(`internal: LLM HTTP ${resp.status}: ${t}`);
    }

    const j: any = await resp.json();
    const content: string = j?.choices?.[0]?.message?.content ?? "";

    let payload: any;
    if (jsonMode) {
      payload = parseJsonSafe(content);
    } else {
      payload = {
        translation: {
          msa: (content || "").trim(),
          dialect: { name: "", text: "" },
          transliteration: "",
        },
        notes: "",
      };
    }

    const now = admin.firestore.FieldValue.serverTimestamp();
    const doc = {
      userId: uid,
      sourceLang: source,
      targetLang: target,
      text,
      translation: payload?.translation?.msa ?? "",
      translationJson: payload,
      dialect: {
        name:
          payload?.translation?.dialect?.name ??
          (dialectEnabled ? dialectName : ""),
        text: payload?.translation?.dialect?.text ?? "",
      },
      normalizedKey,
      provider,
      model,
      isLearned: false,
      createdAt: now,
      updatedAt: now,
    };

    const ref = await db.collection("vocab_entries").add(doc);
    logger.info("Created vocab entry", { uid, id: ref.id, provider, model });

    return { id: ref.id, ...doc, cached: false };
  },
);