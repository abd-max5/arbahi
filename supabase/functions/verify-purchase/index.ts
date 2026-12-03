// التحقق من اشتراكات App Store و Google Play — Supabase Edge Function (Deno)
//
// سياسة المتاجر: الاشتراكات الرقمية داخل تطبيقات iOS/Android يجب أن تتم عبر
// الشراء داخل التطبيق (Apple IAP / Google Play Billing). هذه الدالة هي الجهة
// الوحيدة المخولة بتحديث عمود plan في profiles (عبر service_role).
//
// الأسرار المطلوبة:
//   APPLE_ISSUER_ID, APPLE_KEY_ID, APPLE_PRIVATE_KEY (p8), APPLE_BUNDLE_ID,
//   APPLE_ENVIRONMENT = "Production" | "Sandbox"
//   GOOGLE_SERVICE_ACCOUNT_JSON, GOOGLE_PACKAGE_NAME

import { createClient } from "npm:@supabase/supabase-js@2";
import { decodeJwt, importPKCS8, SignJWT } from "npm:jose@5";

const PLAN_BY_PRODUCT: Record<string, "pro" | "business"> = {
  arbahi_pro_monthly: "pro",
  arbahi_business_monthly: "business",
};

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: unknown, s = 200) =>
  new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

type Verified = {
  productId: string;
  originalTransactionId: string;
  expiresAt: Date | null;
  status: "active" | "grace" | "expired" | "revoked";
  raw: unknown;
};

// ---------------- Apple: App Store Server API ----------------
async function appleToken(): Promise<string> {
  const key = await importPKCS8(Deno.env.get("APPLE_PRIVATE_KEY")!, "ES256");
  return await new SignJWT({ bid: Deno.env.get("APPLE_BUNDLE_ID")! })
    .setProtectedHeader({ alg: "ES256", kid: Deno.env.get("APPLE_KEY_ID")!, typ: "JWT" })
    .setIssuer(Deno.env.get("APPLE_ISSUER_ID")!)
    .setIssuedAt()
    .setExpirationTime("10m")
    .setAudience("appstoreconnect-v1")
    .sign(key);
}

async function verifyApple(transactionId: string): Promise<Verified> {
  const host = Deno.env.get("APPLE_ENVIRONMENT") === "Sandbox"
    ? "https://api.storekit-sandbox.itunes.apple.com"
    : "https://api.storekit.itunes.apple.com";
  const res = await fetch(`${host}/inApps/v1/transactions/${encodeURIComponent(transactionId)}`, {
    headers: { Authorization: `Bearer ${await appleToken()}` },
  });
  if (!res.ok) throw new Error(`apple_${res.status}`);
  const { signedTransactionInfo } = await res.json();
  // الاستجابة قادمة مباشرة من خوادم Apple عبر TLS؛ نفك الحمولة للحصول على الحقول.
  const tx = decodeJwt(signedTransactionInfo) as Record<string, unknown>;
  if (tx.bundleId !== Deno.env.get("APPLE_BUNDLE_ID")) throw new Error("bundle_mismatch");
  const expires = typeof tx.expiresDate === "number" ? new Date(tx.expiresDate) : null;
  const revoked = typeof tx.revocationDate === "number";
  return {
    productId: String(tx.productId),
    originalTransactionId: String(tx.originalTransactionId),
    expiresAt: expires,
    status: revoked ? "revoked" : expires && expires < new Date() ? "expired" : "active",
    raw: tx,
  };
}

// ---------------- Google: Play Developer API ----------------
async function googleAccessToken(): Promise<string> {
  const sa = JSON.parse(Deno.env.get("GOOGLE_SERVICE_ACCOUNT_JSON")!);
  const key = await importPKCS8(sa.private_key, "RS256");
  const assertion = await new SignJWT({ scope: "https://www.googleapis.com/auth/androidpublisher" })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(sa.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt()
    .setExpirationTime("10m")
    .sign(key);
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!res.ok) throw new Error(`google_token_${res.status}`);
  return (await res.json()).access_token;
}

async function verifyGoogle(purchaseToken: string, productId: string): Promise<Verified> {
  const pkg = Deno.env.get("GOOGLE_PACKAGE_NAME")!;
  const token = await googleAccessToken();
  const base = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${pkg}`;
  const res = await fetch(`${base}/purchases/subscriptionsv2/tokens/${encodeURIComponent(purchaseToken)}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (!res.ok) throw new Error(`google_${res.status}`);
  const sub = await res.json();
  const item = (sub.lineItems ?? []).find((l: { productId: string }) => l.productId === productId) ??
    sub.lineItems?.[0];
  if (!item) throw new Error("no_line_item");
  const expires = item.expiryTime ? new Date(item.expiryTime) : null;
  const state: string = sub.subscriptionState ?? "";
  const status: Verified["status"] =
    state === "SUBSCRIPTION_STATE_ACTIVE" ? "active"
    : state === "SUBSCRIPTION_STATE_IN_GRACE_PERIOD" ? "grace"
    : state === "SUBSCRIPTION_STATE_REVOKED" ? "revoked"
    : "expired";

  // يجب الإقرار بالشراء خلال 3 أيام وإلا تسترده Google تلقائياً
  if (sub.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING" && status === "active") {
    await fetch(`${base}/purchases/subscriptions/${item.productId}/tokens/${encodeURIComponent(purchaseToken)}:acknowledge`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: "{}",
    });
  }
  return {
    productId: item.productId,
    originalTransactionId: sub.linkedPurchaseToken ?? purchaseToken,
    expiresAt: expires,
    status,
    raw: sub,
  };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const auth = req.headers.get("Authorization");
  if (!auth) return json({ error: "unauthorized" }, 401);

  const url = Deno.env.get("SUPABASE_URL")!;
  const userClient = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: auth } },
  });
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: u } = await userClient.auth.getUser();
  if (!u.user) return json({ error: "unauthorized" }, 401);

  let body: { store?: string; productId?: string; verificationData?: string; transactionId?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_request" }, 400);
  }

  try {
    let v: Verified;
    if (body.store === "app_store" && body.transactionId) {
      v = await verifyApple(body.transactionId);
    } else if (body.store === "play_store" && body.verificationData && body.productId) {
      v = await verifyGoogle(body.verificationData, body.productId);
    } else {
      return json({ error: "bad_request" }, 400);
    }

    const plan = PLAN_BY_PRODUCT[v.productId];
    if (!plan) return json({ error: "unknown_product" }, 400);

    // منع ربط نفس الإيصال بأكثر من حساب
    const { data: existing } = await admin
      .from("subscriptions")
      .select("user_id")
      .eq("store", body.store)
      .eq("original_transaction_id", v.originalTransactionId)
      .maybeSingle();
    if (existing && existing.user_id !== u.user.id) return json({ error: "receipt_in_use" }, 409);

    await admin.from("subscriptions").upsert({
      user_id: u.user.id,
      plan,
      store: body.store,
      product_id: v.productId,
      original_transaction_id: v.originalTransactionId,
      status: v.status,
      expires_at: v.expiresAt?.toISOString() ?? null,
      raw: v.raw,
    }, { onConflict: "store,original_transaction_id" });

    const active = v.status === "active" || v.status === "grace";
    await admin.from("profiles").update({
      plan: active ? plan : "free",
      plan_expires_at: v.expiresAt?.toISOString() ?? null,
    }).eq("id", u.user.id);

    return json({ plan: active ? plan : "free", expiresAt: v.expiresAt, status: v.status });
  } catch (e) {
    console.error("verify_error", e);
    return json({ error: "verification_failed" }, 502);
  }
});
