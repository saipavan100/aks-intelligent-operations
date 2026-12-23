// Piped into the disposable cluster only. The production server never accepts test credentials.
import {server} from './server.mjs';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StreamableHTTPClientTransport} from '@modelcontextprotocol/sdk/client/streamableHttp.js';
import assert from 'node:assert/strict';

// Check Caddy routing and the actual production listener with anonymous access.
const response=await fetch('http://127.0.0.1:8081/mcp',{method:'POST'});
assert.equal(response.status,401);
assert.equal((await fetch('http://127.0.0.1:8081/other')).status,404);

// Start a separate loopback-only test listener using the real Kubernetes reader.
const token=crypto.randomUUID();
const listener=server(async bearer=>bearer===token);
await new Promise(resolve=>listener.listen(0,'127.0.0.1',resolve));
const url=new URL('http://127.0.0.1:'+listener.address().port+'/mcp');
const client=new Client({name:'kind-probe',version:'1'});
try {
  await client.connect(new StreamableHTTPClientTransport(url,{requestInit:{headers:{Authorization:'Bearer '+token}}}));
  const call=async (name,args={})=>{
    const result=await client.callTool({name,arguments:args});
    assert.ok(!result.isError);
    return JSON.parse(result.content[0].text);
  };
  const result=await call('desk_pods');
  const pod=result.pods[0];
  assert.equal((await call('desk_pod_status',{name:pod.name})).pod.name,pod.name);
  console.log(result.running);
} finally {
  await client.close();
  listener.close();
}
