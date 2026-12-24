import test from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPair, SignJWT} from 'jose';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StreamableHTTPClientTransport} from '@modelcontextprotocol/sdk/client/streamableHttp.js';
import {server,verifier} from './server.mjs';

test('Foundry identity gate and real MCP discovery and calls',async t=>{
  const tenant=crypto.randomUUID(), aud=crypto.randomUUID(), oid=crypto.randomUUID();
  const {privateKey,publicKey}=await generateKeyPair('RS256');
  const sign = (claims={}) => new SignJWT({tid:tenant,oid,aud,
    iss:'https://login.microsoftonline.com/'+tenant+'/v2.0',exp:Math.floor(Date.now()/1000)+90,...claims})
    .setProtectedHeader({alg:'RS256'}).sign(privateKey);
  let reads=0;
  const http=server(verifier(tenant,aud,oid,publicKey),async()=>{
    if (++reads===3) return [];
    if(reads>3) throw Error('private failure');
    return ['Running','Pending','Running','Running'].map((phase,i)=>({
      metadata:{name:'pod-'+i,deletionTimestamp:i===2?'now':null},spec:{sensitive:'private'},
      status:{phase,conditions:[{type:'Ready',status:i===0?'True':'False'}]}
    }));
  });
  await new Promise(r=>http.listen(0,'127.0.0.1',r));
  t.after(()=>http.close());
  const url=new URL('http://127.0.0.1:'+http.address().port+'/mcp');
  for(const token of ['',await sign({tid:crypto.randomUUID()}),await sign({oid:crypto.randomUUID()}),await sign({aud:'wrong'}),await sign({exp:1}),await sign({iss:'fake'})]){
    assert.equal((await fetch(url,{method:'POST',headers:{Authorization:'Bearer '+token}})).status,401);
  }
  assert.equal(reads,0);
  const client=new Client({name:'test',version:'1'});
  await client.connect(new StreamableHTTPClientTransport(url,{requestInit:{headers:{Authorization:'Bearer '+await sign()}}}));
  t.after(()=>client.close());
  assert.deepEqual((await client.listTools()).tools.map(x=>x.name),['desk_pods','desk_pod_status','desk_deployments','desk_services','desk_events']);
  for (const [name,args] of [
    ['desk_pods',{namespace:'kube-system'}],
    ['desk_pod_status',{name:'pod-0',namespace:'edge'}],
    ['delete_pod',{name:'pod-0'}]
  ]) assert.ok((await client.callTool({name,arguments:args})).isError);
  const status=name=>client.callTool({name:'desk_pod_status',arguments:{name}});
  assert.ok((await status('../secrets')).isError);
  assert.equal(reads,0);
  assert.equal(JSON.parse((await status('pod-0')).content[0].text).pod.ready,true);
  const call=()=>client.callTool({name:'desk_pods',arguments:{}});
  const output=(await call()).content[0].text;
  assert.ok(!output.includes('private'));
  const {total,running,ready}=JSON.parse(output);
  assert.deepEqual([total,running,ready],[4,2,1]);
  assert.equal(JSON.parse((await call()).content[0].text).total,0);
  const failure=await call();
  assert.ok(failure.isError);
  assert.ok(!JSON.stringify(failure).includes('private'));
});

test('resource tools expose only selected status fields',async t=>{
  const sample = {
    deployments:[{metadata:{name:'bridge',annotations:{private:'secret'}},spec:{replicas:2,template:{secret:'hidden'}},status:{readyReplicas:1}}],
    services:[{metadata:{name:'bridge'},spec:{type:'LoadBalancer',clusterIP:'private',ports:[{port:443,protocol:'TCP'}]}}],
    events:[{metadata:{name:'e'},reason:'BackOff',message:'sensitive details',type:'Warning',involvedObject:{kind:'Pod',name:'bridge'}}]
  };
  const http=server(async token=>token==='safe',async()=>[],async kind=>sample[kind]);
  await new Promise(r=>http.listen(0,'127.0.0.1',r));
  t.after(()=>http.close());
  const client=new Client({name:'test',version:'1'});
  await client.connect(new StreamableHTTPClientTransport(new URL('http://127.0.0.1:'+http.address().port+'/mcp'),{requestInit:{headers:{Authorization:'Bearer safe'}}}));
  t.after(()=>client.close());
  for(const kind of Object.keys(sample)){
    const r=await client.callTool({name:'desk_'+kind,arguments:{}});
    assert.equal(r.isError,undefined);
    const out=JSON.parse(r.content[0].text);
    assert.equal(out.namespace,'desk-mcp');
    assert.equal(out.items.length,1);
    assert.ok(!JSON.stringify(out).includes('sensitive'));
    assert.ok(!JSON.stringify(out).includes('private'));
    assert.ok(!JSON.stringify(out).includes('hidden'));
    assert.ok((await client.callTool({name:'desk_'+kind,arguments:{namespace:'kube-system'}})).isError);
  }
});
