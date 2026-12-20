const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
};
const fail = (status: number) => new Response(null, { status, headers: cors });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return fail(204);
  if (req.method !== "GET") return fail(405);
  const id = new URL(req.url).searchParams.get("id");
  if (!id || !/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(id)) return fail(400);
  try {
    const base = new URL(Deno.env.get("SUPABASE_URL")!);
    const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const result = await fetch(new URL("/rest/v1/rpc/guest_photo_source", base), {
      method: "POST",
      headers: { apikey: key, Authorization: "Bearer " + key, "Content-Type": "application/json" },
      body: JSON.stringify({ p_photo_id: id }),
    });
    if (!result.ok) return fail(502);
    const source = await result.json();
    if (typeof source !== "string") return fail(404);
    const url = new URL(source);
    // Only fetch existing EcoSpot objects, without forwarding credentials or redirects.
    if (url.origin !== base.origin ||
        !url.pathname.startsWith("/storage/v1/object/public/report-photos/") ||
        url.username || url.password) return fail(404);
    const photo = await fetch(url, { redirect: "error" });
    const type = photo.headers.get("content-type") ?? "";
    if (!photo.ok || !["image/jpeg", "image/png", "image/webp"].includes(type)) return fail(404);
    return new Response(photo.body, {
      headers: { ...cors, "Content-Type": type, "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" },
    });
  } catch {
    return fail(502);
  }
});
