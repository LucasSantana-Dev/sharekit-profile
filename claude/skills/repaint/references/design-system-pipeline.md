# Design-system pipeline (DTCG, Style Dictionary, Stitch, shadcn)

Read when the project keeps its tokens as W3C DTCG JSON, builds them with Style Dictionary, or generates screens with Stitch. It extends Gate 3 and Phase 2 of SKILL.md. It never replaces Gate 1 (identity): tokens carry the identity, they do not choose it.

## 1. DTCG token file

Required on every token: `$value` and `$type` (a group-level `$type` is inherited). Recommended: `$description`, `$extensions`. Groups nest as `category.role.variant`, semantic over primitive (`color.action.primary`, not `color.purple.600`). Aliases use `{path.to.token}` and must resolve.

```json
{
  "color": {
    "text": { "primary": { "$value": "oklch(0.22 0.02 260)", "$type": "color" } },
    "surface": { "base": { "$value": "oklch(0.98 0.01 260)", "$type": "color" } },
    "action": {
      "primary": {
        "$value": "oklch(0.45 0.16 285)",
        "$type": "color",
        "$extensions": {
          "com.harness.a11y": { "contrastAgainst": "color.surface.base", "minRatio": 4.5 }
        }
      },
      "legacy": {
        "$value": "{color.action.primary}",
        "$type": "color",
        "$extensions": {
          "com.harness.deprecated": { "replacedBy": "color.action.primary", "removeIn": "next major" }
        }
      }
    }
  }
}
```

- `com.harness.a11y`: `contrastAgainst` (token path) and `minRatio` (4.5 text, 3 large text and UI). Every color token carries it.
- `com.harness.deprecated`: `true`, or an object naming `replacedBy`. Vendor-prefixed keys under `$extensions` are valid DTCG. Keep a deprecated token for one major cycle, then remove it.
- Color values: any CSS color string works. Newer spec drafts also allow object values (`colorSpace` plus `components`); pick one form per file and check what the build tool version supports.

Check with `node scripts/validate-tokens.mjs <tokens.json>`: errors on a missing `$type` and on an alias that does not resolve (exit 1), warns on a color token with no `com.harness.a11y` (exit 0).

## 2. Style Dictionary build (v4 and later)

Verified against the Style Dictionary docs (Context7, `/style-dictionary/style-dictionary`): hooks take `transform` and `filter` keys (v3 used `transformer` and `matcher`), DTCG `$value`/`$type` files are detected automatically (`usesDtcg`), and tokens expose `$value`, `$type` and `$extensions` in hooks and formats.

```js
// build-tokens.mjs
import StyleDictionary from 'style-dictionary';
import { transformTypes } from 'style-dictionary/enums';

StyleDictionary.registerTransform({
  name: 'name/kebab-semantic',
  type: transformTypes.name,
  transform: (token) => token.path.join('-'),
});

StyleDictionary.registerFilter({
  name: 'is-semantic-color',
  filter: (token) => token.path[0] === 'color',
});

StyleDictionary.registerFormat({
  name: 'json/agent',
  format: ({ dictionary }) =>
    JSON.stringify(
      dictionary.allTokens.map((t) => ({
        name: t.name,
        value: t.$value,
        type: t.$type,
        a11y: t.$extensions?.['com.harness.a11y'] ?? null,
        deprecated: t.$extensions?.['com.harness.deprecated'] ?? null,
      })),
      null,
      2,
    ),
});

const sd = new StyleDictionary({
  source: ['tokens/**/*.json'],
  platforms: {
    css: {
      transforms: ['attribute/cti', 'name/kebab-semantic', 'color/css'],
      buildPath: 'build/',
      files: [
        { destination: 'variables.css', format: 'css/variables', options: { outputReferences: true } },
        { destination: 'tokens.agent.json', format: 'json/agent', filter: 'is-semantic-color' },
      ],
    },
  },
});
await sd.buildAllPlatforms();
```

Outputs: CSS variables (`build/variables.css`) and agent JSON with a11y metadata (`build/tokens.agent.json`). Pin the major in `package.json`. The `transforms` list is explicit on purpose, so a transform-group change in a new minor does not move names. Confirm the predefined transform names against the installed version (`StyleDictionary.hooks.transforms`); this reference did not run the build.

## 3. Governance checklist

- [ ] Components use token CSS variables or the shadcn semantic classes. No raw hex, `rgb()` or `oklch()` literal in component code (grep `components/` for `#[0-9a-fA-F]{3,8}`).
- [ ] Every color token has `com.harness.a11y`, and the declared ratio is measured, not assumed.
- [ ] Semantic tokens cover actions, text, surfaces, borders, focus.
- [ ] A token being removed goes through `com.harness.deprecated` first and stays one major cycle.
- [ ] `validate-tokens.mjs` exits 0, the Style Dictionary build succeeds, `DESIGN.md` matches the tokens.

## 4. Stitch MCP generation

Rule: pass the current `DESIGN.md` (or its token table) in every prompt, and apply the design system to the generated screens, so output follows the locked identity instead of Stitch defaults.

Tool names seen in the Stitch skills docs (google-labs-code/stitch-skills, read through Context7): `generate_screen_from_text` (projectId, prompt, optional `designSystem` asset id, `deviceType` MOBILE, DESKTOP or TABLET), `edit_screens` (projectId, `selectedScreenIds`, prompt), `get_screen` (HTML and screenshot download URLs), `list_design_systems`, `apply_design_system` (projectId, assetId, `selectedScreenInstances` holding only `id` and `sourceScreen`), `create_design_system_from_design_md`. A plain `create_design_system` was not found in those docs: check against your Stitch MCP tool list. The same docs describe two surfaces, `/mcp/v1` (the tools above) and `/mcp/v2` (canvas projects, where `conversation_send_message` replaces the per-action tools). Check which surface your server exposes before calling anything.

Server entry. The host `stitch.googleapis.com` and the `X-Goog-Api-Key` header come from the same docs, but the hosted HTTP endpoint needs the key in a client header, and a committed config cannot hold it. Run the community stdio proxy instead and let a secret broker inject the key into its environment. Example with tokenward:

```bash
claude mcp add --scope user stitch -- tokenward exec STITCH_API_KEY -- npx -y @_davideast/stitch-mcp@<pinned-version> proxy
```

- The key lives in tokenward, stored once by the owner with `tokenward put STITCH_API_KEY`. It never appears in a committed file, a shell history line the agent wrote, or a chat message.
- `tokenward exec` only runs commands on its allowlist. The owner adds the line by hand (for example `exec:npx:@_davideast/stitch-mcp* STITCH_API_KEY`); an agent does not edit the allowlist. Check it with `tokenward allowed`.
- `tokenward exec` refuses interpreters and printing commands (python3, echo), so an HTTP `headersHelper` that shells out to fetch the key cannot work. Use the stdio entry above.
- `@_davideast/stitch-mcp` is a third-party package that receives the key. Pin an exact version, read its source before first use, and re-review on every bump.
- `claude mcp list` showing "Connected" only proves the process started. Call a read-only tool such as `list_projects` once to confirm the key works, and never print the key while debugging. If it was ever exposed in chat or logs, rotate it at the provider (`tokenward rotate`).
- Tools load at session start: restart the session after adding the server.

Prompt shape:

```
<DESIGN.md content or its token table>
Generate a <device> screen for <purpose>.
Use semantic tokens only. Layout and hierarchy: <notes>. Identity cues: <from Gate 1>.
```

Run the slop audit (SKILL.md Phase 4) on the generated HTML before converting it to components. Generated screens are drafts, not output.

## 5. shadcn + CVA mapping

Map token CSS variables onto the shadcn theme variables once, in the global stylesheet, so every shadcn primitive inherits them:

```css
:root {
  --background: var(--color-surface-base);
  --foreground: var(--color-text-primary);
  --primary: var(--color-action-primary);
  --primary-foreground: var(--color-text-on-action);
  --border: var(--color-border-subtle);
  --ring: var(--color-focus-ring);
}
```

Add a brand variant with CVA, referencing the semantic token and never a literal:

```tsx
const buttonVariants = cva('inline-flex items-center rounded-md text-sm', {
  variants: {
    variant: { brand: 'bg-[var(--color-action-primary)] text-[var(--color-text-on-action)]' },
    size: { default: 'h-10 px-4', lg: 'h-11 px-6' },
  },
  compoundVariants: [{ variant: 'brand', size: 'lg', class: 'font-semibold' }],
  defaultVariants: { variant: 'brand', size: 'default' },
});
```

When `components.json` exists, Phase 2 still wins: use its semantic classes and primitives.
