// Run against an isolated DSH_HOME after dsh-install-pstack. No provider credentials are needed.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { createInterface } from 'node:readline';

const home = process.env.DSH_HOME;
assert(home && resolve(home) !== resolve(process.env.HOME, '.dsh'), 'Use an isolated DSH_HOME');
assert.equal(JSON.parse(readFileSync(join(home, 'profiles/acp/package.json'))).dependencies['dsh-pstack'], '0.5.2');
assert(!existsSync(join(home, '.credentials.yaml')), 'Do not use credentials for this mock test');
const launcher = process.argv[2] ?? 'dsh';
const work = mkdtempSync(join(tmpdir(), 'dotfiles-pstack-smoke-'));
const calls = [];
const server = createServer(async (req, res) => {
  try {
    let text = '';
    for await (const chunk of req) text += chunk;
    const body = JSON.parse(text);
    const results = body.messages.filter(message => message.role === 'tool').map(message => message.content);
    const explicit = JSON.stringify(body.messages).includes('EXPLICIT_POTETO_SMOKE');
    const potetoActive = body.messages.some(message => typeof message.content === 'string' && message.content.includes('Poteto workflow is enabled for this session.'));
    calls.push({ model: body.model, results, explicit, potetoActive });
    let fn;
    if (explicit && !results.length) {
      fn = { name: 'skill', arguments: JSON.stringify({ name: 'poteto-mode' }) };
    } else if (!explicit && body.model === 'implementer' && !results.length) {
      fn = {
        name: 'pstack_subagent',
        arguments: JSON.stringify({ description: 'Readonly smoke review', name: 'smoke-reviewer', prompt: 'Verify write denial', agent_preset: 'readonly', provider: 'mock-gpt', model: 'reviewer' }),
      };
    } else if (body.model === 'reviewer' && !results.length) {
      fn = { name: 'write', arguments: JSON.stringify({ file_path: join(work, 'forbidden-file'), content: 'forbidden' }) };
    } else if (body.model === 'reviewer' && results.length === 1) {
      fn = { name: 'bash', arguments: JSON.stringify({ description: 'Verify readonly shell', command: 'printf forbidden > forbidden-shell', timeoutMs: 2000 }) };
    }
    const delta = fn
      ? { role: 'assistant', tool_calls: [{ index: 0, id: `call_${calls.length}`, type: 'function', function: fn }] }
      : { role: 'assistant', content: 'SMOKE_OK' };
    const chunk = { id: `chatcmpl-${calls.length}`, object: 'chat.completion.chunk', created: 1, model: body.model, choices: [{ index: 0, delta, finish_reason: null }] };
    res.writeHead(200, { 'content-type': 'text/event-stream' });
    res.write(`data: ${JSON.stringify(chunk)}\n\n`);
    res.write(`data: ${JSON.stringify({ ...chunk, choices: [{ index: 0, delta: {}, finish_reason: fn ? 'tool_calls' : 'stop' }], usage: { prompt_tokens: 1, completion_tokens: 1, total_tokens: 2 } })}\n\n`);
    res.end('data: [DONE]\n\n');
  } catch (error) {
    res.writeHead(500);
    res.end(error.message);
  }
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const providers = Object.fromEntries([['mock-deepseek', 'implementer'], ['mock-gpt', 'reviewer']].map(([provider, model]) => [provider, {
  api: 'openai-completions', baseURL: `http://127.0.0.1:${server.address().port}/v1`, apiKeyEnv: 'DOTFILES_SMOKE_KEY',
  models: [{ id: model, name: model, contextWindow: 1048576, maxTokens: 4096, input: ['text'] }],
}]));
const patch = join(work, 'mock.patch.json');
writeFileSync(patch, JSON.stringify([
  { id: 'llm-pi-ai', config: { providers } },
  { id: 'acp', config: { provider: 'mock-deepseek', model: 'implementer' } },
  { id: 'session-persistence-jsonl', config: { root: join(work, 'sessions'), compression: 'none' } },
]));

async function runClient(index) {
  const proc = spawn(launcher, ['--profile', 'acp', '--patch', patch], {
    cwd: work,
    env: { ...process.env, DOTFILES_SMOKE_KEY: 'local-mock-only', DSH_TELEMETRY_MODE: 'DISABLED' },
    stdio: ['pipe', 'pipe', 'pipe'],
    detached: true,
  });
  const stop = () => {
    try { process.kill(-proc.pid, 'SIGTERM'); }
    catch (error) { if (error.code !== 'ESRCH') throw error; }
  };
  const closed = once(proc, 'close');
  const pending = new Map();
  let seq = 0;
  let stderr = '';
  proc.stderr.on('data', data => { stderr += data; });
  const fail = error => { for (const { reject } of pending.values()) reject(error); pending.clear(); };
  proc.stdin.on('error', fail);
  proc.on('error', fail);
  proc.on('exit', code => fail(new Error(`DSH exited ${code}`)));
  createInterface({ input: proc.stdout }).on('line', line => {
    try {
      const message = JSON.parse(line);
      if (pending.has(message.id)) {
        const { resolve, reject } = pending.get(message.id);
        pending.delete(message.id);
        message.error ? reject(new Error(JSON.stringify(message.error))) : resolve(message.result);
      } else if (message.id !== undefined) {
        // A readonly denial must succeed without approving an escalation.
        proc.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id: message.id, result: { outcome: { outcome: 'cancelled' } } })}\n`);
      }
    } catch (error) { fail(error); }
  });
  const request = (method, params) => new Promise((resolve, reject) => {
    const id = ++seq;
    pending.set(id, { resolve, reject });
    proc.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', id, method, params })}\n`);
  });
  const timer = setTimeout(() => { fail(new Error('ACP smoke timeout')); stop(); }, 45000);
  try {
    await request('initialize', { protocolVersion: 1, clientCapabilities: {} });
    for (const text of [`DELEGATION_SMOKE_${index}`, 'EXPLICIT_POTETO_SMOKE /poteto-mode']) {
      const session = await request('session/new', { cwd: work, mcpServers: [] });
      assert.equal(session.configOptions.find(option => option.id === 'model').currentValue, JSON.stringify(['mock-deepseek', 'implementer']));
      assert.equal((await request('session/prompt', { sessionId: session.sessionId, prompt: [{ type: 'text', text }] })).stopReason, 'end_turn');
      await request('session/close', { sessionId: session.sessionId });
    }
  } finally {
    clearTimeout(timer);
    proc.stdin.end();
    stop();
    await closed;
    writeFileSync(join(work, `stderr-${index}.log`), stderr);
  }
}

try {
  const outcomes = await Promise.allSettled([runClient(0), runClient(1)]);
  for (const outcome of outcomes) if (outcome.status === 'rejected') throw outcome.reason;
  assert(calls.filter(call => call.model === 'reviewer' && call.results.length === 2).length >= 2);
  for (const call of calls.filter(call => call.model === 'reviewer' && call.results.length === 2)) {
    assert(call.results.every(result => /read-only mode/.test(result)), 'Both write paths must report sandbox denial');
  }
  assert(!calls.some(call => call.potetoActive), 'Poteto must remain off by default');
  assert(calls.some(call => call.explicit && call.results.some(result => result.includes('poteto-mode'))), 'Explicit skill load failed');
  assert(!existsSync(join(work, 'forbidden-file')));
  assert(!existsSync(join(work, 'forbidden-shell')));
  const logs = readdirSync(join(work, 'sessions'), { recursive: true }).filter(path => path.endsWith('.jsonl'));
  const rows = logs.flatMap(path => readFileSync(join(work, 'sessions', path), 'utf8').trim().split('\n').map(JSON.parse));
  for (const [provider, model] of [['mock-deepseek', 'implementer'], ['mock-gpt', 'reviewer']]) {
    assert(rows.some(row => row.type === 'request/context' && row.data.provider === provider && row.data.model === model), `Missing request log for ${provider}`);
  }
  console.log('PASS: ACP delegation, readonly file/shell denial, explicit skill load, default-off, request logs, two parallel clients');
} finally {
  server.close();
  if (process.env.DSH_SMOKE_KEEP === '1') console.log(`Smoke artifacts: ${work}`);
  else rmSync(work, { recursive: true, force: true });
}
