const LINK_HOST = 'dootdoot.dev';
const ENTITY_PATHS = {
  task: '/task',
  notes: '/notes',
  project: '/project',
  area: '/area',
};

const ASSETLINKS = [
  {
    relation: ['delegate_permission/common.handle_all_urls'],
    target: {
      namespace: 'android_app',
      package_name: 'com.codekitties.dootdoot',
      sha256_cert_fingerprints: [
        // Replace with Play Console → App integrity → App signing SHA-256.
        'REPLACE_WITH_PLAY_APP_SIGNING_SHA256',
      ],
    },
  },
];

const AASA = {
  applinks: {
    details: [
      {
        appIDs: [
          // Replace TEAM_ID with the Apple Developer Team ID.
          'REPLACE_WITH_APPLE_TEAM_ID.com.codekitties.dootdoot',
        ],
        components: [
          { '/': '/task/*' },
          { '/': '/notes/*' },
          { '/': '/project/*' },
          { '/': '/area/*' },
        ],
      },
    ],
  },
};

const PLAY_URL =
  'https://play.google.com/store/apps/details?id=com.codekitties.dootdoot';

export function jsonResponse(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'public, max-age=300',
    },
  });
}

export function htmlResponse(html, status = 200) {
  return new Response(html, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}

export function stripUid(raw) {
  const value = String(raw ?? '').trim();
  if (!value) return '';
  return value.split('-')[0];
}

export function normalizeHost(raw) {
  if (raw == null) return null;
  let value = String(raw).trim();
  if (!value) return null;
  if (!value.includes('://')) value = `https://${value}`;
  let uri;
  try {
    uri = new URL(value);
  } catch {
    return null;
  }
  if (uri.protocol !== 'http:' && uri.protocol !== 'https:') return null;
  if (!uri.hostname) return null;
  if (uri.username || uri.password) return null;
  let path = uri.pathname.endsWith('/')
    ? uri.pathname.slice(0, -1)
    : uri.pathname;
  if (path === '/api' || path === '/api/v1') path = '';
  const port = uri.port ? `:${uri.port}` : '';
  return `${uri.protocol}//${uri.hostname}${port}${path}`;
}

function errorPage(message) {
  return htmlResponse(
    `<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>DootDoot link</title>
  </head>
  <body>
    <h1>DootDoot</h1>
    <p>${escapeHtml(message)}</p>
    <p><a href="https://${LINK_HOST}/">Open DootDoot links</a></p>
  </body>
</html>`,
    400,
  );
}

function landingPage() {
  return htmlResponse(`<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>DootDoot</title>
  </head>
  <body>
    <h1>DootDoot</h1>
    <p>Unofficial companion for tududi. Open a task, note, project, or area link from DootDoot, or install the app.</p>
    <p><a href="${PLAY_URL}">Get it on Google Play</a></p>
  </body>
</html>`);
}

function escapeHtml(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

function entityFromPath(pathname) {
  const parts = pathname.split('/').filter(Boolean);
  if (parts.length < 2) return null;
  const kind = parts[0];
  if (!(kind in ENTITY_PATHS)) return null;
  const uid = stripUid(parts[1]);
  if (!uid) return null;
  if (parts.length > 2) {
    const taskDetails =
      kind === 'task' && parts[2] === 'details' && parts.length === 3;
    if (!taskDetails) return null;
  }
  return { kind, uid };
}

export function handleRequest(request) {
  const url = new URL(request.url);
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return htmlResponse('Method not allowed', 405);
  }

  if (url.pathname === '/.well-known/assetlinks.json') {
    return jsonResponse(ASSETLINKS);
  }
  if (
    url.pathname === '/.well-known/apple-app-site-association' ||
    url.pathname === '/apple-app-site-association'
  ) {
    return jsonResponse(AASA);
  }
  if (url.pathname === '/' || url.pathname === '') {
    return landingPage();
  }

  const entity = entityFromPath(url.pathname);
  if (!entity) {
    return errorPage('This DootDoot link is not valid.');
  }

  const host = normalizeHost(url.searchParams.get('host'));
  if (!host) {
    return errorPage(
      'This link is missing a valid tududi server address (host).',
    );
  }

  const target = `${host}${ENTITY_PATHS[entity.kind]}/${entity.uid}`;
  return Response.redirect(target, 302);
}
