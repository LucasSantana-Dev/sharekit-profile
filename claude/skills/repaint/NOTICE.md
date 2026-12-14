# NOTICE

repaint is licensed Apache-2.0. The review-mode files (`references/review.md`, `references/polish.md`, `references/motion.md`) re-express ideas from the sources below in this repo's own words. No text is copied and nothing is fetched at run time. Pins are recorded so a later reader can re-check a source.

## Sources with a recorded licence and commit

| Source | Licence | Pin | Used for |
| --- | --- | --- | --- |
| Jakub Krehel, make-interfaces-feel-better (github.com/jakubkrehel/make-interfaces-feel-better) | MIT | `10f53d8368fdb7c28c3116ce33dc337d29a3e034` | `references/polish.md`: concentric radius, layered shadow in place of depth borders, image outline, optical alignment, hit area, text wrapping, font smoothing, tabular numerals, icon stroke, sizing, states and RTL, `will-change` |
| Jakub Krehel, skills (github.com/jakubkrehel/skills) | MIT | `592aedc44d7d5b3e29740984252902f3e5402a1c` | review scope method in `references/review.md`: scope resolution, blast radius, removed-line leads, introduced / regression / pre-existing classification, incomplete-change checks, read-only rule |
| Emil Kowalski, skills, `emil-design-eng` (github.com/emilkowalski/skills) | MIT | `8191efe18fc813cc77854c0b7dc10960d18130fa` | `references/motion.md`: frequency, easing and duration reference, tooltip timing, toast and drawer durations, button content swap, `@starting-style` entries, spring settings, gesture rules |
| Vercel Labs, web-interface-guidelines (github.com/vercel-labs/web-interface-guidelines) | MIT | `434b7f91364665f2f733b310ec54809bf8f37937` (pinned in `references/web-interface-guidelines.md`) | the guidelines lint in Phase 4 |
| Impeccable by Paul Bakaus (github.com/pbakaus/impeccable) | Apache-2.0 | no commit recorded | checks re-expressed in `references/review.md`: nested cards, browser surfaces, target-size exceptions, text scaling, touch interaction, decorative depth. No detector or binary is used |

## Sources cited at principle level

- nexu-io/open-design: the review method (non-negotiable standards, escalation triggers, remedial order, tiered output) behind the former animation review skill, as cited by the retired `frontend-craft` NOTICE. Its licence is not recorded in this repository, so it is credited at principle level only and nothing was taken from its text.
- The former `ai-slop-audit`, `ui-audit` and `interface-review` skills of this catalogue, whose checks and report shape fed `references/review.md`. They are archived and no longer part of the catalogue.
- Carried over from the retired `frontend-craft` NOTICE, all principle level and not copied:
  - Vercel Labs agent-skills (web-design-guidelines, view-transitions, composition-patterns)
  - LottieFiles motion-design-skill (motion personality archetypes, Disney principles for UI)
  - mblode/agent-skills ui-animation (interruptibility)
  - Motion.dev (spring and GPU animation)
  - Emil Kowalski, Rauno Freiberg, Val Head (motion design philosophy)
  - leonxlnx/taste-skill (aesthetic presets: high-end visual design, minimalist UI, industrial brutalist UI)
  - Anthropic's frontend-design skill (Apache-2.0), premium-frontend-ui by Utkarsh Patrikar (github.com/utkarsh232005), tailwind-design-system (token and theming guidance)

Before taking any external text verbatim, check its licence. This skill keeps outside material at the idea level.
