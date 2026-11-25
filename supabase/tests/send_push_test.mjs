// Node 24 executes erasable TypeScript directly; no service account or live FCM used.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { createPushHandler } from '../functions/send-push/handler.ts';

const reportId = '10000000-0000-0000-0000-000000000001';
const logId = '20000000-0000-0000-0000-000000000001';
const reporter = '00000000-0000-0000-0000-000000000001';
const officer = '00000000-0000-0000-0000-000000000002';
const admin = '00000000-0000-0000-0000-000000000003';
const verifier='00000000-0000-0000-0000-000000000004';
const wilayah='30000000-0000-0000-0000-000000000001';
let account, publicKey;
before(async () => {
  const pair = await crypto.subtle.generateKey({ name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' }, true, ['sign', 'verify']);
  publicKey = pair.publicKey;
  account = { project_id: 'ecospot-test', client_email: 'test@example.test', private_key:
    `-----BEGIN PRIVATE KEY-----\n${Buffer.from(await crypto.subtle.exportKey('pkcs8', pair.privateKey)).toString('base64')}\n-----END PRIVATE KEY-----` };
});
const event = (table = 'status_logs', type = 'INSERT', record = { id: logId, report_id: reportId }) =>
  ({ schema: 'public', table, type, record });
function fixture(options = {}) {
  const calls = [], sent = [], patches = [];
  let oauthCalls = 0, activeEvent;
  const config = { supabaseUrl: 'https://example.supabase.co', serviceRoleKey: 'test-service-role',
    webhookSecret: 'test-webhook-secret', serviceAccount: JSON.stringify(account), ...options.config };
  const handler = createPushHandler(config, async (url, init) => {
    calls.push(url);
    assert.ok(init.signal instanceof AbortSignal);
    if (options.offline) throw TypeError('raw upstream credential details');
    if (url === 'https://oauth2.googleapis.com/token') {
      oauthCalls++;
      if (options.oauthFailure) return Response.json({ error: options.oauthFailure, error_description: 'raw private credential details' }, { status: 400 });
      const jwt = new URLSearchParams(init.body).get('assertion');
      const [header, payload, signature] = jwt.split('.');
      const claims = JSON.parse(Buffer.from(payload, 'base64url'));
      assert.equal(claims.scope, 'https://www.googleapis.com/auth/firebase.messaging');
      assert.equal(claims.aud, 'https://oauth2.googleapis.com/token');
      assert.equal(claims.exp - claims.iat, 3600);
      assert.ok(await crypto.subtle.verify('RSASSA-PKCS1-v1_5', publicKey,
        Buffer.from(signature, 'base64url'), Buffer.from(`${header}.${payload}`)));
      return Response.json({ access_token: 'test-oauth', expires_in: 3600 });
    }
    if (url.includes('fcm.googleapis.com')) {
      assert.equal(init.headers.Authorization, 'Bearer test-oauth');
      const body = JSON.parse(init.body).message; sent.push(body);
      if (options.senderMismatch) return Response.json({ error: { details: [{ errorCode: 'SENDER_ID_MISMATCH' }], message: 'raw token details' } }, { status: 403 });
      if (options.expired) return Response.json({ error: { details: [{ errorCode: 'UNREGISTERED' }] } }, { status: 404 });
      if (options.fcmFailure) return Response.json({ error: { message: 'raw private key failure' } }, { status: 500 });
      return Response.json({ name: 'projects/ecospot-test/messages/1' });
    }
    assert.equal(init.headers.apikey, config.serviceRoleKey);
    if (config.serviceRoleKey.startsWith('sb_secret_')) assert.equal(init.headers.Authorization, undefined);
    const parsed = new URL(url);
    if (options.databaseFailure) return Response.json({ code: '42501', message: 'raw role token details' }, { status: 403 });
    if (parsed.pathname.endsWith('/reports')) return Response.json(options.missingReport ? [] : [{
      id: reportId, reporter_id: reporter, assigned_to: officer, status: options.reportStatus ?? ((activeEvent?.table==='reports'&&activeEvent?.type==='INSERT')||activeEvent?.table==='report_routing_logs'?'baru':'diverifikasi'),
      updated_at: '2026-10-25T10:00:00+00:00',
      wilayah_id:wilayah,routing_version:options.routingVersion??(activeEvent?.table==='report_routing_logs'?1:0),
    }]);
    if (parsed.pathname.endsWith('/status_logs')) return Response.json(options.missingLog ? [] : [{
      id: logId, report_id: reportId, status: options.status ?? 'selesai',
    }]);
    if(parsed.pathname.endsWith('/report_routing_logs'))return Response.json(options.missingRouting?[]:[{
      id:logId,report_id:reportId,routing_version:options.logVersion??1,aksi:options.routeAction??'teruskan',to_wilayah_id:wilayah,
    }]);
    if(parsed.pathname.endsWith('/rpc/report_push_recipients')){
      if(options.noToken)return Response.json([]);
      if(parsed.searchParams.get('p_assignment')==='true')return Response.json([{id:officer,peran:'petugas',fcm_token:'officer-token'}]);
      const recipient=options.fallback?admin:verifier;
      return Response.json([{id:recipient,peran:options.fallback?'admin':'verifikator',fcm_token:options.verifierNoToken?null:`${recipient}-token`}]);
    }
    if (init.method === 'PATCH') { patches.push({ query: parsed.searchParams, body: JSON.parse(init.body) }); return new Response(null, { status: 204 }); }
    if (options.noToken) return Response.json([]);
    if (parsed.searchParams.get('peran') === 'eq.admin') return Response.json([{ id: admin, peran: 'admin', fcm_token: 'admin-token' }]);
    const id = parsed.searchParams.get('id').slice(3);
    return Response.json([{ id, peran: id === officer ? 'petugas' : 'warga', fcm_token: `${id}-token` }]);
  });
  const invoke = (body = event(), header = 'test-webhook-secret') => { activeEvent=body; return handler(new Request('https://example.test', {
    method: 'POST', headers: { 'x-ecospot-webhook-secret': header }, body: JSON.stringify(body),
  })); };
  return { handler, invoke, calls, sent, patches, oauthCalls: () => oauthCalls };
}
test('custom secret required before DB calls; methods restricted', async () => {
  const f = fixture();
  assert.equal((await f.invoke(event(), 'wrong')).status, 401);
  assert.equal((await f.handler(new Request('https://example.test'))).status, 405);
  assert.equal(f.calls.length, 0);
});
test('bad/oversized payload rejected without DB access', async () => {
  const f = fixture();
  assert.equal((await f.invoke({})).status, 400);
  assert.equal((await f.invoke({ padding: 'x'.repeat(33000) })).status, 413);
  assert.equal((await f.invoke(event('status_logs', 'INSERT', { report_id: '../bad' }))).status, 400);
  assert.equal(f.calls.length, 0);
});
test('missing secret fails closed', async () => {
  const f = fixture({ config: { webhookSecret: '' } });
  assert.equal((await f.invoke()).status, 503); assert.equal(f.calls.length, 0);
});
test('new Supabase secret key authenticates with apikey without pretending to be JWT', async () => {
  const f = fixture({ config: { serviceRoleKey: 'sb_secret_test-fixture-only' } });
  assert.equal((await f.invoke()).status, 200);
  assert.equal(f.sent.length, 1);
});
test('status log sends to persisted reporter, signs JWT, caches OAuth', async () => {
  const f = fixture();
  for (let i = 0; i < 2; i++) assert.equal((await f.invoke()).status, 200);
  assert.equal(f.oauthCalls(), 1);
  assert.equal(f.sent[0].data.recipient_id, reporter);
  assert.equal(f.sent[0].data.report_id, reportId);
  assert.match(f.sent[0].notification.body, /Selesai/);
  assert.equal(f.sent[0].token, `${reporter}-token`);
});
test('report insert uses scoped verifier recipients; initial Baru log skipped', async () => {
  const f = fixture();
  await f.invoke(event('reports', 'INSERT', { id: reportId, reporter_id: 'forged' }));
  assert.equal(f.sent[0].data.recipient_id, verifier);
  const initial = fixture({ status: 'baru' }); await initial.invoke();
  assert.equal(initial.sent.length, 0);
});
const assignment = () => ({ ...event('reports', 'UPDATE', {
  id: reportId, assigned_to: officer, updated_at: '2026-10-25T10:00:00+00:00',
}), old_record: { assigned_to: null } });
test('assignment sends to assigned officer only, without changing status', async () => {
  const f = fixture(); await f.invoke(assignment());
  assert.equal(f.sent.length, 1); assert.equal(f.sent[0].data.recipient_id, officer);
  assert.equal(f.calls.some((url) => url.includes('reports') && url.includes('PATCH')), false);
});
test('unchanged/unassigned/stale assignments skipped', async () => {
  const f = fixture();
  const same = assignment(); same.old_record.assigned_to = officer;
  await f.invoke(same);
  const removed = assignment(); removed.record.assigned_to = null; await f.invoke(removed);
  const stale = assignment(); stale.record.updated_at = 'old'; await f.invoke(stale);
  assert.equal(f.sent.length, 0);
});
test('missing rows and no-token recipients skip OAuth/FCM', async () => {
  for (const options of [{ missingReport: true }, { missingLog: true }, { noToken: true }]) {
    const f = fixture(options); assert.equal((await f.invoke()).status, 200);
    assert.equal(f.oauthCalls(), 0); assert.equal(f.sent.length, 0);
  }
});
test('expired token cleared conditionally against delivered token', async () => {
  const f = fixture({ expired: true }); const result = await f.invoke();
  assert.equal(result.status, 200);
  assert.equal(f.patches[0].query.get('id'), `eq.${reporter}`);
  assert.equal(f.patches[0].query.get('fcm_token'), `eq.${reporter}-token`);
  assert.deepEqual(f.patches[0].body, { fcm_token: null });
});
test('FCM/network failures hide raw errors and preserve token', async () => {
  for (const options of [{ fcmFailure: true }, { offline: true }]) {
    const f = fixture(options); const result = await f.invoke();
    assert.equal(result.status, 502);
    assert.doesNotMatch(await result.text(), /raw|private|test-service-role|test-webhook-secret/);
    assert.equal(f.patches.length, 0);
  }
});
test('database permission failures include only safe stage/status/SQL code', async () => {
  const f = fixture({ databaseFailure: true });
  const result = await f.invoke(); const body = await result.json();
  assert.equal(result.status, 502); assert.equal(body.code, 'DATABASE_REPORTS');
  assert.equal(body.upstream_status, 403); assert.equal(body.reason, '42501');
  assert.doesNotMatch(JSON.stringify(body), /raw|test-service-role|test-webhook-secret/);
});
test('malformed service account, Android JSON and invalid private key have separate safe diagnoses', async () => {
  for (const [serviceAccount, code] of [
    ['not-json-secret', 'FIREBASE_SERVICE_ACCOUNT_JSON'],
    [JSON.stringify({ project_info: { project_id: 'android-config' } }), 'FIREBASE_SERVICE_ACCOUNT_FIELDS'],
    [JSON.stringify({ ...account, private_key: 'invalid-private-material' }), 'FIREBASE_PRIVATE_KEY'],
  ]) {
    const f = fixture({ config: { serviceAccount } }); const result = await f.invoke(); const body = await result.json();
    assert.equal(result.status, 502); assert.equal(body.code, code);
    assert.doesNotMatch(JSON.stringify(body), /not-json-secret|invalid-private-material/);
    assert.equal(f.sent.length, 0);
  }
});
test('OAuth rejection reports allowlisted reason and hides provider description', async () => {
  for (const reason of ['invalid_grant', 'unexpected-secret-value']) {
    const f = fixture({ oauthFailure: reason }); const result = await f.invoke(); const body = await result.json();
    assert.equal(result.status, 502); assert.equal(body.code, 'FIREBASE_OAUTH');
    assert.equal(body.upstream_status, 400);
    assert.equal(body.reason, reason === 'invalid_grant' ? reason : undefined);
    assert.doesNotMatch(JSON.stringify(body), /raw|credential|unexpected-secret-value/);
  }
});
test('network TypeError is reported as database connection failure', async () => {
  const f = fixture({ offline: true }); const result = await f.invoke();
  assert.equal((await result.json()).code, 'DATABASE_NETWORK');
});
test('FCM sender mismatch reports safe reason without exposing token', async () => {
  const f = fixture({ senderMismatch: true }); const result = await f.invoke(); const body = await result.json();
  assert.equal(result.status, 502); assert.equal(body.diagnostics[0].code, 'FCM_SEND');
  assert.equal(body.diagnostics[0].reason, 'SENDER_ID_MISMATCH');
  assert.equal(body.diagnostics[0].upstream_status, 403);
  assert.doesNotMatch(JSON.stringify(body), /raw|token details/);
});
test('fallback recipient uses district admin selected by SQL, never all admins',async()=>{
 const f=fixture({fallback:true});await f.invoke(event('reports','INSERT',{id:reportId}));
 assert.equal(f.sent[0].data.recipient_id,admin);
 assert.ok(f.calls.some(url=>url.includes('/rpc/report_push_recipients')));
 assert.equal(f.calls.some(url=>url.includes('peran=eq.admin')),false);
});
test('a verifier without token causes no fallback broadcast',async()=>{
 const f=fixture({verifierNoToken:true});await f.invoke(event('reports','INSERT',{id:reportId}));
 assert.equal(f.sent.length,0);assert.equal(f.oauthCalls(),0);
});
test('routing notification requires persisted current log/version/destination',async()=>{
 for(const options of [{},{missingRouting:true},{logVersion:0}]){
  const f=fixture(options);
  const response=await f.invoke(event('report_routing_logs','INSERT',{id:logId,report_id:reportId}));
  assert.equal(response.status,200);
  assert.equal(f.sent.length,options.missingRouting||options.logVersion===0?0:1);
  if(f.sent.length)assert.equal(f.sent[0].data.event_id,`routing:${logId}`);
 }
});
test('old INSERT notifications are skipped once routing version has advanced',async()=>{
 const f=fixture({routingVersion:1});await f.invoke(event('reports','INSERT',{id:reportId}));
 assert.equal(f.sent.length,0);
});
