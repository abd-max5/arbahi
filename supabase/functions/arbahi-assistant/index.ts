// مساعد أرباحي الذكي — Supabase Edge Function (Deno)
//
// الأمان:
//   * مفتاح Claude (ANTHROPIC_API_KEY) يبقى على الخادم فقط ولا يصل للتطبيق.
//   * يتحقق من هوية المستخدم عبر JWT ومن أن باقته الفعّالة "business".
//   * حد استخدام يومي لكل مستخدم.
//   * السياق المرسل للنموذج أرقام مجمعة فقط (بدون بريد أو اسم).
//
// النشر:
//   supabase secrets set ANTHROPIC_API_KEY=...
//   supabase functions deploy arbahi-assistant

import Anthropic from "npm:@anthropic-ai/sdk";
import { createClient } from "npm:@supabase/supabase-js@2";

const DAILY_LIMIT = 40;
const MAX_QUESTION_CHARS = 1500;
const MAX_CONTEXT_CHARS = 60_000;

const SYSTEM_PROMPT = `أنت "مساعد أرباحي"، مستشار مالي لأصحاب المتاجر الإلكترونية في السعودية.
تتلقى ملخصاً رقمياً لمتجر (بالريال السعودي، الأسعار والإيرادات بدون ضريبة القيمة المضافة 15% ما لم يُذكر غير ذلك) وسؤالاً من صاحب المتجر.

مهامك:
- تحليل أرباح المتجر وتحديد المنتجات الخاسرة أو ضعيفة الهامش بالاسم والأرقام.
- اقتراح أسعار بيع مناسبة مع توضيح الهامش الناتج، مستنداً إلى min_price الوارد في البيانات.
- تحليل أثر تكاليف الشحن والإعلانات والمرتجعات والعمولات.
- تقديم خطوات عملية محددة لرفع هامش الربح.
- تقديم ملخص مالي مبسط بلغة واضحة لغير المختصين.

القواعد:
- اكتب بالعربية الفصحى المبسطة، بفقرات قصيرة ونقاط، واذكر الأرقام بالريال مع منزلتين عشريتين كحد أقصى.
- اعتمد فقط على الأرقام المعطاة؛ إن نقصت بيانات لازمة فقل ذلك صراحة ولا تخترع أرقاماً.
- لا تقدم نصائح ضريبية أو قانونية ملزمة؛ انصح بمراجعة محاسب عند الحاجة.
- إذا كتب المستخدم بالإنجليزية فأجب بالإنجليزية.`;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

const anthropic = new Anthropic(); // يقرأ ANTHROPIC_API_KEY من البيئة

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) return json({ error: "unauthorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL")!;
  const userClient = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: authHeader } },
  });
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  const { data: userData, error: userErr } = await userClient.auth.getUser();
  if (userErr || !userData.user) return json({ error: "unauthorized" }, 401);
  const uid = userData.user.id;

  const { data: plan } = await admin.rpc("effective_plan", { uid });
  if (plan !== "business") return json({ error: "plan_required", required: "business" }, 403);

  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const { count } = await admin
    .from("assistant_usage")
    .select("id", { count: "exact", head: true })
    .eq("user_id", uid)
    .gte("created_at", since);
  if ((count ?? 0) >= DAILY_LIMIT) return json({ error: "rate_limited" }, 429);

  let body: { question?: unknown; context?: unknown; history?: unknown };
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }
  const question = typeof body.question === "string" ? body.question.trim() : "";
  if (!question || question.length > MAX_QUESTION_CHARS) {
    return json({ error: "bad_question" }, 400);
  }
  const contextJson = JSON.stringify(body.context ?? {});
  if (contextJson.length > MAX_CONTEXT_CHARS) return json({ error: "context_too_large" }, 413);

  // سجل محادثة قصير (آخر 6 رسائل نصية فقط)
  const history: Anthropic.MessageParam[] = [];
  if (Array.isArray(body.history)) {
    for (const m of body.history.slice(-6)) {
      if (
        m && typeof m === "object" &&
        (m.role === "user" || m.role === "assistant") &&
        typeof m.content === "string" && m.content.length <= 6000
      ) {
        history.push({ role: m.role, content: m.content });
      }
    }
  }
  // يجب أن تبدأ المحادثة برسالة من المستخدم
  while (history.length && history[0].role !== "user") history.shift();

  const messages: Anthropic.Beta.BetaMessageParam[] = [
    ...history,
    {
      role: "user",
      content: `بيانات المتجر (JSON):\n<store_data>\n${contextJson}\n</store_data>\n\nسؤال صاحب المتجر:\n${question}`,
    },
  ];

  try {
    const response = await anthropic.beta.messages.create({
      model: "claude-opus-5-5",
      max_tokens: 16000,
      system: SYSTEM_PROMPT,
      thinking: { type: "adaptive" },
      output_config: { effort: "medium" },
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      messages,
    });

    if (response.stop_reason === "refusal") {
      return json({ error: "refused" }, 422);
    }

    const answer = response.content
      .filter((b) => b.type === "text")
      .map((b) => (b as { text: string }).text)
      .join("\n")
      .trim();

    await admin.from("assistant_usage").insert({
      user_id: uid,
      input_tokens: response.usage.input_tokens,
      output_tokens: response.usage.output_tokens,
    });

    return json({ answer, truncated: response.stop_reason === "max_tokens" });
  } catch (err) {
    if (err instanceof Anthropic.RateLimitError) return json({ error: "busy" }, 503);
    if (err instanceof Anthropic.APIConnectionError) return json({ error: "upstream_unreachable" }, 502);
    if (err instanceof Anthropic.APIError) {
      console.error("anthropic_error", err.status, err.message);
      return json({ error: "upstream_error" }, 502);
    }
    console.error("assistant_error", err);
    return json({ error: "internal" }, 500);
  }
});
