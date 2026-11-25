type Row = Record<string, unknown>;
type Fetcher = typeof fetch;
export type PushConfig = {
  supabaseUrl: string;
  serviceRoleKey: string;
  webhookSecret: string;
  serviceAccount: string;
};
type Recipient = { id: string; fcm_token: string; peran: string };
type Event = {
  type: string;
  table: string;
  schema: string;
  record: Row;
  old_record?: Row;
};
class InvalidWebhook extends Error {}
class PushFailure extends Error {
  readonly code: string;
  readonly upstreamStatus?: number;
  readonly reason?: string;
  constructor(
    code: string,
    message: string,
    upstreamStatus?: number,
    reason?: string,
  ) {
    super(message);
    this.code = code;
    this.upstreamStatus = upstreamStatus;
    this.reason = reason;
  }
}
const diagnostic = (error: unknown) =>
  error instanceof PushFailure
    ? {
      code: error.code,
      message: error.message,
      ...(error.upstreamStatus
        ? { upstream_status: error.upstreamStatus }
        : {}),
      ...(error.reason ? { reason: error.reason } : {}),
    }
    : {
      code: "PUSH_INTERNAL",
      message:
        "Notifikasi belum terkirim. Periksa konfigurasi dan koneksi layanan.",
    };
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
const statuses: Record<string, string> = {
  diverifikasi: "Diverifikasi",
  diproses: "Diproses",
  selesai: "Selesai",
  ditolak: "Ditolak",
};
const encoder = new TextEncoder();
const encode = (value: Uint8Array) =>
  btoa(String.fromCharCode(...value))
    .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const jsonPart = (value: unknown) =>
  encode(encoder.encode(JSON.stringify(value)));
const response = (status: number, body: Row) => Response.json(body, { status });

async function secretMatches(
  expected: string,
  supplied: string,
): Promise<boolean> {
  // Compare fixed-size digests, including when lengths differ.
  const hash = async (value: string) =>
    new Uint8Array(
      await crypto.subtle.digest("SHA-256", encoder.encode(value)),
    );
  const [a, b] = await Promise.all([hash(expected), hash(supplied)]);
  let difference = 0;
  for (let i = 0; i < a.length; i++) difference |= a[i] ^ b[i];
  return difference === 0;
}

export function createPushHandler(
  config: PushConfig,
  fetcher: Fetcher = fetch,
) {
  let cached: { token: string; until: number } | undefined;
  let refreshing: Promise<string> | undefined;
  const request = (url: string, init: RequestInit = {}) =>
    fetcher(url, { ...init, signal: AbortSignal.timeout(12_000) });
  const database = async (
    table: string,
    query: string,
    init: RequestInit = {},
  ) => {
    try {
      const result = await request(
        `${config.supabaseUrl}/rest/v1/${table}?${query}`,
        {
          ...init,
          headers: {
            apikey: config.serviceRoleKey,
            // New secret API keys are not JWTs; the gateway authenticates apikey.
            ...(!config.serviceRoleKey.startsWith("sb_secret_")
              ? { Authorization: `Bearer ${config.serviceRoleKey}` }
              : {}),
            "Content-Type": "application/json",
            ...init.headers,
          },
        },
      );
      if (!result.ok) {
        const body = await result.json().catch(() => ({}));
        const reason = typeof body.code === "string" &&
            /^(PGRST\d{3}|42501|42P01|42703)$/.test(body.code)
          ? body.code
          : undefined;
        throw new PushFailure(
          `DATABASE_${table.toUpperCase()}`,
          "Database notifikasi belum dapat diakses. Periksa key server dan hak akses tabel.",
          result.status,
          reason,
        );
      }
      const rows = result.status === 204 ? [] : await result.json();
      if (!Array.isArray(rows)) {
        throw new PushFailure(
          "DATABASE_RESPONSE",
          "Respons database notifikasi belum sesuai.",
        );
      }
      return rows;
    } catch (error) {
      if (error instanceof PushFailure) throw error;
      throw new PushFailure(
        "DATABASE_NETWORK",
        "Koneksi ke database notifikasi belum berhasil.",
      );
    }
  };
  function serviceAccount() {
    let account;
    try {
      account = JSON.parse(config.serviceAccount);
    } catch (_) {
      throw new PushFailure(
        "FIREBASE_SERVICE_ACCOUNT_JSON",
        "Secret FIREBASE_SERVICE_ACCOUNT harus berisi seluruh JSON private key dari Firebase Service accounts.",
      );
    }
    if (
      !account || typeof account !== "object" ||
      typeof account.client_email !== "string" ||
      typeof account.private_key !== "string" ||
      !/^[a-z][a-z0-9-]{4,62}$/.test(account.project_id ?? "")
    ) {
      throw new PushFailure(
        "FIREBASE_SERVICE_ACCOUNT_FIELDS",
        "Secret FIREBASE_SERVICE_ACCOUNT belum sesuai. Gunakan private key Service accounts, bukan google-services.json.",
      );
    }
    return account;
  }
  async function exchangeToken(): Promise<string> {
    const account = serviceAccount();
    const now = Math.floor(Date.now() / 1000);
    const claim = `${jsonPart({ alg: "RS256", typ: "JWT" })}.${
      jsonPart({
        iss: account.client_email,
        scope: "https://www.googleapis.com/auth/firebase.messaging",
        aud: "https://oauth2.googleapis.com/token",
        iat: now,
        exp: now + 3600,
      })
    }`;
    const pem = account.private_key.replace(/-----[^-]+-----/g, "").replace(
      /\s/g,
      "",
    );
    let key: CryptoKey;
    let signature: ArrayBuffer;
    try {
      key = await crypto.subtle.importKey(
        "pkcs8",
        Uint8Array.from(atob(pem), (character) => character.charCodeAt(0)),
        { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
        false,
        ["sign"],
      );
      signature = await crypto.subtle.sign(
        "RSASSA-PKCS1-v1_5",
        key,
        encoder.encode(claim),
      );
    } catch (_) {
      throw new PushFailure(
        "FIREBASE_PRIVATE_KEY",
        "Private key Firebase tidak dapat dipakai. Periksa kelengkapan JSON Service accounts.",
      );
    }
    try {
      const result = await request("https://oauth2.googleapis.com/token", {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({
          grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
          assertion: `${claim}.${encode(new Uint8Array(signature))}`,
        }),
      });
      if (!result.ok) {
        const failure = await result.json().catch(() => ({}));
        const reason = [
            "invalid_grant",
            "invalid_client",
            "unauthorized_client",
            "access_denied",
            "invalid_scope",
          ].includes(failure.error)
          ? failure.error
          : undefined;
        throw new PushFailure(
          "FIREBASE_OAUTH",
          "Otorisasi Google ditolak. Periksa service account dan private key Firebase.",
          result.status,
          reason,
        );
      }
      const body = await result.json();
      if (
        typeof body.access_token !== "string" ||
        !Number.isFinite(body.expires_in)
      ) {
        throw new PushFailure(
          "FIREBASE_OAUTH_RESPONSE",
          "Respons otorisasi Google belum sesuai.",
        );
      }
      cached = {
        token: body.access_token,
        until: Date.now() + (body.expires_in - 60) * 1000,
      };
      return cached.token;
    } catch (error) {
      if (error instanceof PushFailure) throw error;
      throw new PushFailure(
        "FIREBASE_OAUTH_NETWORK",
        "Koneksi otorisasi Google belum berhasil.",
      );
    }
  }
  async function accessToken(): Promise<string> {
    if (cached && cached.until > Date.now()) return cached.token;
    refreshing ??= exchangeToken().finally(() => {
      refreshing = undefined;
    });
    return refreshing;
  }

  async function recipients(
    event: Event,
  ): Promise<
    {
      users: Recipient[];
      reportId: string;
      title: string;
      body: string;
      eventId: string;
    } | null
  > {
    const record = event.record;
    const logEvent = event.table === "status_logs" && event.type === "INSERT";
    const routingEvent = event.table === "report_routing_logs" && event.type === "INSERT";
    const newReport = event.table === "reports" && event.type === "INSERT";
    const assignment = event.table === "reports" && event.type === "UPDATE";
    if (!logEvent && !routingEvent && !newReport && !assignment) return null;
    const reportId = logEvent || routingEvent ? record.report_id : record.id;
    if (typeof reportId !== "string" || !uuid.test(reportId)) {
      throw new InvalidWebhook("Laporan tidak valid.");
    }
    const reports = await database(
      "reports",
      `select=id,reporter_id,assigned_to,status,updated_at,wilayah_id,routing_version&id=eq.${reportId}`,
    );
    const report = reports[0];
    if (!report) return null;
    let query: string;
    let title: string;
    let body: string;
    let eventId: string;
    let scopedUsers: Recipient[] | undefined;
    if (logEvent) {
      if (typeof record.id !== "string" || !uuid.test(record.id)) {
        throw new InvalidWebhook("Log tidak valid.");
      }
      const logs = await database(
        "status_logs",
        `select=id,report_id,status&id=eq.${record.id}&report_id=eq.${reportId}`,
      );
      const log = logs[0];
      // Initial Baru is handled once by reports INSERT, not sent to the reporter.
      if (!log || !statuses[log.status]) return null;
      query = `id=eq.${report.reporter_id}`;
      title = "Status laporan diperbarui";
      body = `Laporan Anda kini berstatus ${statuses[log.status]}.`;
      eventId = `status:${log.id}`;
    } else if (newReport || routingEvent) {
      if (report.status !== "baru") return null;
      if (newReport && report.routing_version !== 0) return null;
      let routedAction: string | undefined;
      if (routingEvent) {
        if (typeof record.id !== "string" || !uuid.test(record.id)) throw new InvalidWebhook("Log routing tidak valid.");
        const entries = await database("report_routing_logs", `select=id,report_id,routing_version,aksi,to_wilayah_id&id=eq.${record.id}&report_id=eq.${reportId}`);
        const entry = entries[0];
        if (!entry || entry.routing_version !== report.routing_version || entry.to_wilayah_id !== report.wilayah_id) return null;
        routedAction = entry.aksi;
      }
      // SQL resolves scope and fallback using profiles, including tokenless verifiers.
      scopedUsers = await database("rpc/report_push_recipients", `p_report_id=${reportId}&p_assignment=false`);
      query = "";
      title = routingEvent ? (routedAction === "teruskan" ? "Laporan diteruskan" : "Laporan dipindahkan") : "Laporan baru";
      body = "Ada laporan baru yang perlu diperiksa.";
      eventId = routingEvent ? `routing:${record.id}` : `baru:${reportId}`;
    } else {
      if (
        !event.old_record ||
        record.assigned_to === event.old_record.assigned_to ||
        typeof record.assigned_to !== "string" ||
        !uuid.test(record.assigned_to) ||
        report.assigned_to !== record.assigned_to ||
        report.status !== "diverifikasi" ||
        report.updated_at !== record.updated_at
      ) return null;
      query = `id=eq.${record.assigned_to}&peran=eq.petugas`;
      scopedUsers = await database("rpc/report_push_recipients", `p_report_id=${reportId}&p_assignment=true`);
      title = "Tugas baru";
      body = "Anda mendapat tugas penanganan laporan.";
      eventId = `tugas:${reportId}:${record.updated_at}`;
    }
    const users: Recipient[] = scopedUsers ?? await database(
      "profiles",
      `select=id,peran,fcm_token&fcm_token=not.is.null&${query}`,
    );
    return { users, reportId, title, body, eventId };
  }

  return async (incoming: Request): Promise<Response> => {
    if (incoming.method !== "POST") {
      return response(405, { message: "Gunakan permintaan POST." });
    }
    if (
      !config.webhookSecret || !config.serviceRoleKey || !config.supabaseUrl ||
      !config.serviceAccount
    ) {
      return response(503, {
        message: "Konfigurasi notifikasi belum lengkap.",
      });
    }
    if (
      !(await secretMatches(
        config.webhookSecret,
        incoming.headers.get("x-ecospot-webhook-secret") ?? "",
      ))
    ) {
      return response(401, { message: "Akses webhook ditolak." });
    }
    let event: Event;
    try {
      // Read a bounded body; do not rely on the caller's Content-Length.
      const reader = incoming.body?.getReader();
      if (!reader) {
        return response(400, { message: "Isi webhook tidak valid." });
      }
      let text = "";
      let size = 0;
      const decoder = new TextDecoder();
      while (true) {
        const { value, done } = await reader.read();
        if (done) break;
        size += value.byteLength;
        if (size > 32768) {
          await reader.cancel();
          return response(413, { message: "Isi webhook terlalu besar." });
        }
        text += decoder.decode(value, { stream: true });
      }
      event = JSON.parse(text + decoder.decode());
      if (
        event?.schema !== "public" || !event.record ||
        typeof event.record !== "object" || Array.isArray(event.record)
      ) {
        return response(400, { message: "Isi webhook tidak valid." });
      }
    } catch (_) {
      return response(400, { message: "Isi webhook tidak valid." });
    }
    try {
      const target = await recipients(event);
      if (!target) return response(200, { sent: 0, skipped: true });
      const users = target.users.filter((user) =>
        typeof user.fcm_token === "string" && user.fcm_token.length > 0
      );
      if (!users.length) return response(200, { sent: 0, skipped: true });
      const token = await accessToken();
      const account = serviceAccount();
      const failures: ReturnType<typeof diagnostic>[] = [];
      const send = async (user: Recipient) => {
        try {
          const result = await request(
            `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
            {
              method: "POST",
              headers: {
                Authorization: `Bearer ${token}`,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                message: {
                  token: user.fcm_token,
                  notification: { title: target.title, body: target.body },
                  data: {
                    report_id: target.reportId,
                    recipient_id: user.id,
                    event_id: target.eventId,
                  },
                  android: {
                    priority: "HIGH",
                    ttl: "86400s",
                    notification: {
                      tag: target.eventId,
                      icon: "ic_stat_ecospot",
                    },
                  },
                },
              }),
            },
          );
          if (result.ok) {
            await result.body?.cancel();
            return "sent";
          }
          const failure = await result.json().catch(() => ({}));
          if (result.status === 401) cached = undefined;
          if (
            failure.error?.details?.some((detail: Row) =>
              detail.errorCode === "UNREGISTERED"
            )
          ) {
            // Never erase a newer token that was refreshed during delivery.
            await database(
              "profiles",
              `id=eq.${user.id}&fcm_token=eq.${
                encodeURIComponent(user.fcm_token)
              }`,
              {
                method: "PATCH",
                headers: { Prefer: "return=minimal" },
                body: JSON.stringify({ fcm_token: null }),
              },
            );
            return "expired";
          }
          const reason = failure.error?.details?.map((detail: Row) =>
            detail.errorCode
          ).find((value: unknown) =>
            [
              "SENDER_ID_MISMATCH",
              "THIRD_PARTY_AUTH_ERROR",
              "QUOTA_EXCEEDED",
              "INVALID_ARGUMENT",
            ].includes(value as string)
          );
          failures.push(
            diagnostic(
              new PushFailure(
                "FCM_SEND",
                "Firebase belum menerima pengiriman. Periksa izin FCM dan kesamaan proyek Firebase aplikasi/server.",
                result.status,
                reason,
              ),
            ),
          );
          return "failed";
        } catch (error) {
          failures.push(
            diagnostic(
              error instanceof PushFailure ? error : new PushFailure(
                "FCM_NETWORK",
                "Koneksi pengiriman Firebase belum berhasil.",
              ),
            ),
          );
          return "failed";
        }
      };
      const outcomes: string[] = [];
      // Leave room for DB/OAuth calls under the Edge outgoing-connection limit.
      for (let start = 0; start < users.length; start += 4) {
        outcomes.push(
          ...await Promise.all(users.slice(start, start + 4).map(send)),
        );
      }
      const sent = outcomes.filter((outcome) => outcome === "sent").length;
      const failed = outcomes.filter((outcome) => outcome === "failed").length;
      // No tokens, credentials, raw FCM errors, or private report content in logs/responses.
      return response(failed ? 502 : 200, {
        sent,
        failed,
        expired: outcomes.filter((outcome) => outcome === "expired").length,
        ...(failed
          ? {
            diagnostics: [
              ...new Map(failures.map((item) => [JSON.stringify(item), item]))
                .values(),
            ],
            message:
              "Sebagian notifikasi belum terkirim. Periksa layanan notifikasi.",
          }
          : {}),
      });
    } catch (error) {
      return response(error instanceof InvalidWebhook ? 400 : 502, {
        ...(error instanceof InvalidWebhook
          ? { code: "INVALID_WEBHOOK", message: "Data webhook tidak valid." }
          : diagnostic(error)),
      });
    }
  };
}
