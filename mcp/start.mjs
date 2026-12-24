import {server, verifier} from './server.mjs';
const {TENANT, AUDIENCE, PROJECT_OID, MCP_TOKEN_SHA256} = process.env;
server(verifier(TENANT, AUDIENCE, PROJECT_OID, undefined, MCP_TOKEN_SHA256)).listen(8080,'127.0.0.1');
