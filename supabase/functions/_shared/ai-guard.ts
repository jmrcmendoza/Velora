import { createClient } from "npm:@supabase/supabase-js@2";

import { type AIEndpoint, RequestError, canonicalize, validatePayload, isRecord } from "./ai-input.ts";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Expose-Headers": "Retry-After",
};
const promptVersion = "2026-10-22-v2";

export async function serveAIRequest<T>(
  endpoint: AIEndpoint,
  req: Request,
  generate: (payload: T) => Promise<Response>,
): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return failure("Method not allowed", 405);
  try {
    const authorization = req.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) return failure("Sign in to continue", 401);
    const url = requiredEnv("SUPABASE_URL");
    const publicKey = Deno.env.get("SUPABASE_ANON_KEY")
      ?? JSON.parse(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS") ?? "{}").default;
    if (!publicKey) throw new Error("Missing server configuration");
    const userClient = createClient(url, publicKey, { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } });
    const { data, error } = await userClient.auth.getUser();
    if (error || !data.user) return failure("Sign in to continue", 401);
    const allowed = await userClient.rpc("is_current_user_family_allowed");
    if (allowed.error || allowed.data !== true) return failure("This account is not on the Velora family invite list.", 403);
    const payload = await readPayload(req, endpoint);
    const canonical = structuredClone(payload);
    if (isRecord(canonical.healthSnapshot) && typeof canonical.healthSnapshot.date === "string") {
      canonical.healthSnapshot.date = canonical.healthSnapshot.date.slice(0, 10);
    }
    const model = Deno.env.get(`OPENAI_${endpoint.replaceAll("-", "_").toUpperCase()}_MODEL`) ?? "gpt-5.4-mini";
    const requestHash = await sha256(JSON.stringify(canonicalize({ promptVersion, model, payload: canonical })));
    // Only the verified user id above reaches privileged accounting. These RPCs are service-role only.
    const admin = createClient(url, requiredEnv("SUPABASE_SERVICE_ROLE_KEY"), { auth: { persistSession: false, autoRefreshToken: false } });
    const claim = await admin.rpc("claim_ai_request", { p_user_id: data.user.id, p_endpoint: endpoint, p_request_hash: requestHash });
    if (claim.error) return failure("AI is temporarily unavailable. Local guidance is still available.", 503);
    const reservation = claim.data as { state: string; response?: unknown; lease_id?: string; retry_after?: number };
    if (reservation.state === "cached") return responseJSON(reservation.response);
    if (reservation.state !== "allowed" || !reservation.lease_id) {
      const status = reservation.state === "quota" ? 429 : 409;
      return failure(status === 429 ? "Today's AI allowance has been reached. Local coaching is still available." : "This guidance is already being prepared. Try again shortly.", status, reservation.retry_after ?? 3);
    }
    let response: Response;
    try {
      response = await generate(payload as T);
    } catch {
      response = failure("AI could not finish this request. Please try again.", 502);
    }
    let cachedResponse: unknown = null;
    if (response.ok) {
      try { cachedResponse = await response.clone().json(); } catch { /* Never cache an invalid response. */ }
    }
    await admin.rpc("finish_ai_request", {
      p_user_id: data.user.id, p_endpoint: endpoint, p_request_hash: requestHash,
      p_lease_id: reservation.lease_id, p_response: cachedResponse,
    });
    return response;
  } catch (error) {
    return error instanceof RequestError
      ? failure(error.message, error.status)
      : failure("AI is temporarily unavailable. Please try again.", 503);
  }
}

async function readPayload(req: Request, endpoint: AIEndpoint): Promise<Record<string, unknown>> {
  const maxBytes = endpoint === "meal-estimate" ? 8 * 1024 * 1024 : 256 * 1024;
  if (Number(req.headers.get("Content-Length")) > maxBytes) throw new RequestError("Request is too large", 413);
  if (!req.body) throw new RequestError("Request body is required");
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let length = 0;
  while (true) {
    const { done, value } = await reader.read();
    if (done) break;
    length += value.byteLength;
    if (length > maxBytes) { await reader.cancel(); throw new RequestError("Request is too large", 413); }
    chunks.push(value);
  }
  const bytes = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
  let payload: unknown;
  try { payload = JSON.parse(new TextDecoder().decode(bytes)); } catch { throw new RequestError("Invalid JSON body"); }
  validatePayload(payload, endpoint);
  return payload as Record<string, unknown>;
}

async function sha256(text: string): Promise<string> {
  return Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text))), (b) => b.toString(16).padStart(2, "0")).join("");
}
function requiredEnv(name: string): string { const value = Deno.env.get(name); if (!value) throw new Error("Missing server configuration"); return value; }
function responseJSON(payload: unknown, status = 200, extra: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(payload), { status, headers: { ...cors, "Content-Type": "application/json", ...extra } });
}
function failure(message: string, status: number, retryAfter?: number): Response {
  return responseJSON({ error: message }, status, retryAfter === undefined ? {} : { "Retry-After": String(retryAfter) });
}
