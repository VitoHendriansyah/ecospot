import assert from 'node:assert/strict';
import { test } from 'node:test';

const base = 'https://example.supabase.co';
const id = '00000000-0000-0000-0000-000000000001';
const source = base + '/storage/v1/object/public/report-photos/private-account/photo.jpg';
let handler;
globalThis.Deno = {
  env: { get: (key) => key === 'SUPABASE_URL' ? base : 'server-only-key' },
  serve: (fn) => { handler = fn; },
};
await import('../functions/guest-photo/index.ts');

test('public photo sends bytes without exposing source URL or service key', async () => {
  const original = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url, options) => {
    calls.push({ url: String(url), options });
    if (calls.length === 1) return Response.json(source);
    return new Response(new Uint8Array([1, 2, 3]), { headers: { 'Content-Type': 'image/jpeg' } });
  };
  try {
    const response = await handler(new Request(base + '/functions/v1/guest-photo?id=' + id));
    assert.equal(response.status, 200);
    assert.deepEqual([...new Uint8Array(await response.arrayBuffer())], [1, 2, 3]);
    assert.equal(response.headers.get('Cache-Control'), 'no-store');
    assert.equal(response.headers.get('Location'), null);
    assert.equal(calls[0].options.headers.Authorization, 'Bearer server-only-key');
    assert.equal(calls[1].options.headers, undefined);
    assert.equal(calls[1].options.redirect, 'error');
  } finally {
    globalThis.fetch = original;
  }
});

test('rejected or missing photo and external URLs never download objects', async () => {
  const original = globalThis.fetch;
  for (const value of [null, 'https://other.example/image.jpg', base + '/rest/v1/profiles']) {
    let calls = 0;
    globalThis.fetch = async () => { calls++; return Response.json(value); };
    try {
      const response = await handler(new Request(base + '/functions/v1/guest-photo?id=' + id));
      assert.equal(response.status, 404);
      assert.equal(calls, 1);
    } finally {
      globalThis.fetch = original;
    }
  }
});
