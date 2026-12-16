import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { validate } from './validate-tokens.mjs';

const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const run = (f) =>
  spawnSync(process.execPath, [here('./validate-tokens.mjs'), here(f)], { encoding: 'utf8' });

test('valid fixture: exit 0, warns on a color without a11y metadata', () => {
  const r = run('./fixtures/tokens-valid.json');
  assert.equal(r.status, 0);
  assert.match(r.stderr, /color\.action\.primary: color token has no com\.harness\.a11y/);
});

test('invalid fixture: exit 1, missing $type and unresolved alias', () => {
  const r = run('./fixtures/tokens-invalid.json');
  assert.equal(r.status, 1);
  assert.match(r.stderr, /spacing\.md: missing \$type/);
  assert.match(r.stderr, /alias \{color\.missing\.token\} does not resolve/);
});

test('group $type is inherited by child tokens', () => {
  const data = JSON.parse(readFileSync(here('./fixtures/tokens-valid.json'), 'utf8'));
  assert.deepEqual(validate(data).errors, []);
});

test('no argument: usage and exit 2', () => {
  const r = spawnSync(process.execPath, [here('./validate-tokens.mjs')], { encoding: 'utf8' });
  assert.equal(r.status, 2);
});
