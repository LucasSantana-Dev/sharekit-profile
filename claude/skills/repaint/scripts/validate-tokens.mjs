#!/usr/bin/env node
// Validate a DTCG token JSON file. Node stdlib only.
// usage: node validate-tokens.mjs <tokens.json>
// errors (exit 1):   token with $value but no $type (own or inherited from a group $type),
//                    alias {a.b.c} that does not resolve to a token.
// warnings (exit 0): color token with no $extensions["com.harness.a11y"].
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ALIAS = /\{([^{}]+)\}/g;

export function validate(root) {
  const errors = [];
  const warnings = [];
  const tokens = new Map(); // dotted path -> { node, type }

  const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

  function walk(node, path, inheritedType) {
    if (!isObj(node)) return;
    const type = typeof node.$type === 'string' ? node.$type : inheritedType;
    if ('$value' in node) {
      tokens.set(path.join('.'), { node, type });
      return;
    }
    for (const key of Object.keys(node)) {
      if (key.startsWith('$')) continue;
      walk(node[key], [...path, key], type);
    }
  }
  walk(root, [], undefined);

  for (const [name, { node, type }] of tokens) {
    if (!type) errors.push(`${name}: missing $type`);
    const refs = [];
    const scan = (v) => {
      if (typeof v === 'string') for (const m of v.matchAll(ALIAS)) refs.push(m[1].trim());
      else if (Array.isArray(v)) v.forEach(scan);
      else if (isObj(v)) Object.values(v).forEach(scan);
    };
    scan(node.$value);
    for (const ref of refs) {
      if (!tokens.has(ref)) errors.push(`${name}: alias {${ref}} does not resolve`);
    }
    if (type === 'color' && !node.$extensions?.['com.harness.a11y']) {
      warnings.push(`${name}: color token has no com.harness.a11y metadata`);
    }
  }
  return { errors, warnings, count: tokens.size };
}

function main() {
  const file = process.argv[2];
  if (!file) {
    console.error('usage: node validate-tokens.mjs <tokens.json>');
    process.exit(2);
  }
  let data;
  try {
    data = JSON.parse(readFileSync(file, 'utf8'));
  } catch (e) {
    console.error(`ERROR cannot read ${file}: ${e.message}`);
    process.exit(1);
  }
  const { errors, warnings, count } = validate(data);
  for (const w of warnings) console.warn(`WARN  ${w}`);
  for (const e of errors) console.error(`ERROR ${e}`);
  console.log(`${count} tokens, ${errors.length} errors, ${warnings.length} warnings`);
  process.exit(errors.length ? 1 : 0);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main();
