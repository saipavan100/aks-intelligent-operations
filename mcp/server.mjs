import { createHash, timingSafeEqual } from 'node:crypto';
import { createServer } from 'node:http';
import { get } from 'node:https';
import { readFileSync } from 'node:fs';
import { z } from 'zod';
import { createRemoteJWKSet, jwtVerify } from 'jose';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js';

// Select exactly one mode at startup. A malformed digest must never enable another login path.
export function verifier(tenant, audience, principal, keys, digest = process.env.MCP_TOKEN_SHA256) {
  if (digest) {
    if (!/^[0-9a-f]{64}$/i.test(digest)) throw Error('Invalid MCP token digest');
    const expected = Buffer.from(digest, 'hex');
    return async token => typeof token === 'string' && token.length > 0 &&
      timingSafeEqual(createHash('sha256').update(token).digest(), expected);
  }
  // Without a dedicated bearer credential, require the Foundry project managed identity.
  for (const id of [tenant, audience, principal]) {
    if (!/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(id ?? '')) throw Error('Missing identity configuration');
  }
  keys ??= createRemoteJWKSet(new URL('https://login.microsoftonline.com/' + tenant + '/discovery/v2.0/keys'));
  return async token => {
    const { payload } = await jwtVerify(token, keys, {
      issuer: 'https://login.microsoftonline.com/' + tenant + '/v2.0',
      audience, algorithms: ['RS256'], requiredClaims: ['exp','tid','oid']
    });
    return payload.tid === tenant && payload.oid === principal;
  };
}

// Only one fixed Kubernetes API path. Read the projected token on every call for rotation.
export function pods() {
  const root = '/var/run/secrets/kubernetes.io/serviceaccount/';
  return new Promise((resolve, reject) => {
    const req = get('https://kubernetes.default.svc/api/v1/namespaces/desk-mcp/pods', {
      ca: readFileSync(root + 'ca.crt'),
      headers: {Authorization: 'Bearer ' + readFileSync(root + 'token','utf8').trim()},
      signal: AbortSignal.timeout(5000)
    }, res => {
      let body = '';
      res.setEncoding('utf8');
      res.on('error', reject);
      res.on('data', part => { body += part; if (body.length > 4194304) res.destroy(Error('Too large')); });
      res.on('end', () => {
        try {
          if (res.statusCode !== 200) throw Error('Kubernetes unavailable');
          resolve(JSON.parse(body).items);
        } catch (err) { reject(err); }
      });
    });
    req.on('error', reject);
  });
}

// Never return raw pod specs, environment variables, annotations or log text.
export function snapshot(items) {
  const rows = items.map(({metadata, status}) => ({
    name: metadata.name, phase: status?.phase ?? 'Unknown',
    ready: status?.conditions?.some(c => c.type === 'Ready' && c.status === 'True') ?? false,
    terminating: Boolean(metadata.deletionTimestamp),
    restarts: (status?.containerStatuses ?? []).reduce((n,c) => n + c.restartCount, 0)
  }));
  return {namespace:'desk-mcp', observedAt:new Date().toISOString(), total:rows.length,
    running:rows.filter(p => p.phase === 'Running' && !p.terminating).length,
    ready:rows.filter(p => p.ready && !p.terminating).length, pods:rows};
}

export function server(authorize, read = pods) {
  return createServer(async (req,res) => {
    const end = code => { res.writeHead(code); res.end(); };
    if (req.url === '/healthz') return end(200);
    if (req.url !== '/mcp') return end(404);
    if (req.headers.origin) return end(403);
    const token = /^Bearer (\S+)$/i.exec(req.headers.authorization ?? '')?.[1];
    if (!token || !await authorize(token).catch(() => false)) return end(401);
    if (req.method !== 'POST') return end(405);
    // Stateless Streamable HTTP. No shared client sessions or cached pod answers.
    const mcp = new McpServer({name:'desk-reader',version:'1.0.0'});
    mcp.registerTool('desk_pods', {
      description:'Fresh pod counts and statuses in desk-mcp only. Running excludes terminating pods. Ready is separate.',
      // Never silently ignore a requested namespace and answer for a different one.
      inputSchema:z.strictObject({}), annotations:{readOnlyHint:true, destructiveHint:false}
    }, async () => {
      try { return {content:[{type:'text', text:JSON.stringify(snapshot(await read()))}]}; }
      catch { return {isError:true, content:[{type:'text',text:'Cannot read desk-mcp pods'}]}; }
    });
    // Filter the same permitted list in memory. The caller cannot supply an API path.
    mcp.registerTool('desk_pod_status', {
      description:'Look up a single desk-mcp pod by exact name, including readiness and restart count.',
      inputSchema:z.strictObject({name:z.string().min(1).max(253).regex(/^[a-z0-9][a-z0-9.-]*$/)}),
      annotations:{readOnlyHint:true, destructiveHint:false}
    }, async ({name}) => {
      try {
        const {namespace,observedAt,pods} = snapshot(await read());
        const pod = pods.find(p=>p.name===name) ?? null;
        return {content:[{type:'text',text:JSON.stringify({namespace,observedAt,pod})}]};
      } catch { return {isError:true,content:[{type:'text',text:'Cannot read desk-mcp pods'}]}; }
    });
    const transport = new StreamableHTTPServerTransport({sessionIdGenerator:undefined, enableJsonResponse:true});
    res.on('close', () => void mcp.close());
    try {
      await mcp.connect(transport);
      await transport.handleRequest(req,res);
    } catch { if (!res.headersSent) end(500); else res.end(); }
  });
}
