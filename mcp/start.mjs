import {server, verifier} from './server.mjs';
const {TENANT, AUDIENCE, PROJECT_OID} = process.env;
server(verifier(TENANT, AUDIENCE, PROJECT_OID)).listen(8080,'127.0.0.1');
