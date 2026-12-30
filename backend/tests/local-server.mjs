// The real API on this computer only, for mobile/test/sync_server_test.dart.
// It keeps data in memory and accepts any login token as a test learner, so it
// must never be deployed. Prints its port when ready; stops with its parent.
import {createServer} from 'node:http';
import {sha256} from '../src/auth.js';
import {createWorker} from '../src/worker.js';
import {database} from './d1.mjs';

const {binding} = await database();
export const testLogin = async request => {
  const subject = request.headers.get('authorization').slice(7);
  return {id: await sha256(`test\0${subject}`), provider: 'google', subject};
};
const worker = createWorker(testLogin);
const server = createServer(async (incoming, outgoing) => {
  const chunks = []; for await (const chunk of incoming) chunks.push(chunk);
  const response = await worker.fetch(new Request(`http://127.0.0.1${incoming.url}`, {
    method: incoming.method, headers: incoming.headers, ...(chunks.length ? {body: Buffer.concat(chunks)} : {}),
  }), {DB: binding, APP_ENV: 'test'});
  outgoing.writeHead(response.status, Object.fromEntries(response.headers)).end(Buffer.from(await response.arrayBuffer()));
});
server.listen(0, '127.0.0.1', () => console.log(server.address().port));
process.stdin.resume().on('end', () => process.exit(0));
