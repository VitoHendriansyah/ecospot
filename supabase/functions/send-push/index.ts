import { createPushHandler } from "./handler.ts";

let databaseKey = "";
try {
  databaseKey =
    JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? "{}").default ?? "";
} catch (_) { /* Invalid configuration fails closed in the handler. */ }
databaseKey ||= Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

Deno.serve(createPushHandler({
  supabaseUrl: Deno.env.get("SUPABASE_URL") ?? "",
  serviceRoleKey: databaseKey,
  webhookSecret: Deno.env.get("PUSH_WEBHOOK_SECRET") ?? "",
  serviceAccount: Deno.env.get("FIREBASE_SERVICE_ACCOUNT") ?? "",
}));
