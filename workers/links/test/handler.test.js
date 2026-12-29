import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import {
  handleRequest,
  normalizeHost,
  stripUid,
} from '../src/handler.js';

function get(path) {
  return handleRequest(new Request(`https://dootdoot.dev${path}`));
}

describe('normalizeHost', () => {
  test('accepts https origins and strips /api', () => {
    assert.equal(
      normalizeHost('https://app.tududi.com/api/'),
      'https://app.tududi.com',
    );
  });

  test('allows http LAN hosts', () => {
    assert.equal(
      normalizeHost('http://zima.local:3002'),
      'http://zima.local:3002',
    );
  });

  test('rejects javascript and credentials', () => {
    assert.equal(normalizeHost('javascript:alert(1)'), null);
    assert.equal(normalizeHost('https://user:pass@evil.example'), null);
    assert.equal(normalizeHost(''), null);
  });
});

describe('stripUid', () => {
  test('drops tududi slug suffixes', () => {
    assert.equal(stripUid('abc123-clean-the-backyard'), 'abc123');
  });
});

describe('handleRequest', () => {
  test('serves assetlinks.json as JSON', async () => {
    const response = get('/.well-known/assetlinks.json');
    assert.equal(response.status, 200);
    assert.match(response.headers.get('content-type'), /application\/json/);
    const body = await response.json();
    assert.equal(body[0].target.package_name, 'com.codekitties.dootdoot');
  });

  test('serves apple-app-site-association as JSON', async () => {
    const response = get('/.well-known/apple-app-site-association');
    assert.equal(response.status, 200);
    assert.match(response.headers.get('content-type'), /application\/json/);
    const body = await response.json();
    assert.ok(body.applinks.details[0].appIDs[0].includes('com.codekitties.dootdoot'));
  });

  test('redirects a valid task link to the tududi host', () => {
    const response = get(
      '/task/tsk_abc?host=' + encodeURIComponent('https://app.tududi.com'),
    );
    assert.equal(response.status, 302);
    assert.equal(response.headers.get('location'), 'https://app.tududi.com/task/tsk_abc');
  });

  test('redirects notes, projects, and areas and keeps a path prefix', () => {
    const host = encodeURIComponent('https://home.example/tududi');
    assert.equal(
      get(`/notes/n1?host=${host}`).headers.get('location'),
      'https://home.example/tududi/notes/n1',
    );
    assert.equal(
      get(`/project/p1-slug?host=${host}`).headers.get('location'),
      'https://home.example/tududi/project/p1',
    );
    assert.equal(
      get(`/area/a1?host=${host}`).headers.get('location'),
      'https://home.example/tududi/area/a1',
    );
  });

  test('rejects missing or invalid host', async () => {
    const missing = get('/task/tsk_abc');
    assert.equal(missing.status, 400);
    const bad = get('/task/tsk_abc?host=' + encodeURIComponent('javascript:alert(1)'));
    assert.equal(bad.status, 400);
    const text = await bad.text();
    assert.match(text, /valid tududi server/);
  });
});
