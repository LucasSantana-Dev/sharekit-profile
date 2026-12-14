# Polish lens (review mode only)

Precedence: the project's own tokens win, then repaint's tokens (SKILL.md Gate 3: 120 / 200 / 320ms motion, the radius and spacing caps), then the values in this file. A value here is a reference for review, not a new default, and build mode never reads this file.

Use it when the request asks for detail polish ("feels off", "polish this", "details"). Findings use review.md's severities. Unless a row says otherwise a polish finding is minor, and it is major only when it hurts reading, input or access. Express every fix in the project's own styling system (Tailwind class in a Tailwind project, plain CSS in a CSS project).

Method: replay motion at 10% speed in the browser's animation panel and walk every state (hover, focus, active, loading, empty). What looks wrong slowed down is subtly wrong at full speed. Without a render, mark visual claims "not verified".

Source and license: re-expressed from the MIT-licensed make-interfaces-feel-better skill (commit in NOTICE.md). Nothing is copied.

## 1. Surfaces

- **Concentric radius.** For nested rounded surfaces, outer radius = inner radius + the padding between them. Equal radii on parent and child make the inner one look pinched. Skip the rule when the padding is above about 24px: those are separate surfaces and each picks its own radius. Check against the project's radius tokens first; if the sum is not a token, flag the nesting, not the number.
- **Shadow in place of a depth border.** A border that exists only to fake elevation on a button, card or container is better as a layered, transparent box-shadow: a 1px ring at roughly 6% black, a short soft lift, a wider ambient layer. Hover raises each alpha by about 2 points. In dark mode use one 1px white ring at roughly 8%, because layered shadows vanish on dark. Keep real borders for dividers, table cells, hairlines in dense UI, selected or focus states and form inputs. Do not flag a border that carries structure or state.
- **Image outline.** Content images get a 1px inset outline (outline-offset -1px) in pure black at 10% in light mode and pure white at 10% in dark mode. A tinted near-black or near-white, or the accent colour, reads as dirt on the edge. Outline, not border, so the image keeps its size. This is an alpha edge, not a surface or text colour, so Gate 3's rule against `#000` and `#fff` tokens does not apply to it.
- **Optical alignment.** Geometric centre is not visual centre. A button with an icon takes about 2px less padding on the icon side. A play triangle sits about 2px right of centre. Stars, carets and arrows are best fixed in the SVG itself, with a 1px margin as the fallback.
- **Hit area.** Touch or mobile targets reach 44x44px. Dense desktop UI reaches 40x40px at least. A smaller visible control (a 20px checkbox) extends its target with a pseudo-element. Two targets never overlap: shrink the pseudo-element instead. Overlap is major. This sits beside SKILL.md Gate 3 (touch targets at 44px) and review.md's 24px target-size floor; on a touch surface the stricter one governs.

## 2. Typography

- **Wrapping.** Headings and short titles take `text-wrap: balance` (it only acts on about 6 lines or fewer in Chromium, 10 in Firefox, so a balanced long paragraph is a wasted rule). Paragraphs, captions, list items and card text take `text-wrap: pretty`. Long text of 10+ lines, code and pre-formatted text take neither.
- **Font smoothing.** `-webkit-font-smoothing: antialiased` once at the root, never per element, so heading and body render at the same weight. It only affects macOS and is harmless elsewhere.
- **Tabular numerals.** Any value that changes or lines up (counters, timers, prices that update, numeric table columns, scoreboards) uses `font-variant-numeric: tabular-nums`. Leave it off static display numbers, phone numbers, zip codes and version strings. Some faces redraw the digit 1 under it; check it still looks right. A changing value that shifts layout is major.
- **Scope.** None of this changes the chosen font family. Do not recommend a paid or proprietary face to satisfy a polish item, and keep a fallback stack when the brand face is commercial.

## 3. Icons

- **Stroke follows text weight** on a 24px grid: 1.5px beside regular (400) text at 14 to 16px, 2px beside medium or semibold (500 to 600), 2.5px beside bold or an emphasised standalone icon. One stroke weight per icon set on a surface, and never two icon libraries on one surface. Size inline icons about 1em to 1.25em, relative to the text's cap height.
- **One SVG per icon, recoloured by state.** Draw with `currentColor`, strip hard-coded fill and stroke on import, and drive hover, selected and disabled from CSS colour and opacity. Separate asset files per state are a finding.
- **Outline by default, fill for the active state** (selected tab, toggled bookmark, liked heart).
- **Design at render size.** Check every icon at the smallest size it ships (often 16px). Prefer a simplified glyph over scaled-down detail, use the set's native grid sizes (16, 20, 24) and not fractional scales, and use SVG, not raster.
- **RTL.** Flip directional icons: back and forward arrows, navigation chevrons, send glyphs, list and indent marks, speaker waves tied to reading direction. Do not flip logos, checkmarks, clocks, pencils or media playback controls. For composite icons judge each part: an overlay badge may keep its corner while the base glyph flips.
- **Names.** An icon-only control has an accessible name; a decorative icon is hidden from assistive technology (this overlaps the accessibility audit and is rated there).

## 4. Performance details

- **`transition: all` and bare `transition-all`** are named in the guidelines lint as an anti-pattern (major). List the exact properties that change. In Tailwind, `transition-transform` covers transform, translate, scale and rotate; use the bracket form for a mixed list.
- **`will-change`** only on compositor-friendly properties (transform, opacity, filter), only when first-frame stutter is observed, and never as a blanket rule or on properties the GPU cannot composite (colour, padding, top, left, width, height). Broad or permanent `will-change` costs memory per layer: flag it.

## 5. What this lens does not rate

Motion timing, easing, springs, enter and exit patterns and press scale belong to the motion lens (motion.md), not here. Do not double count a finding across the two lenses.

## 6. Reporting

Group findings by section, one row per systemic issue with every affected location listed. Use the finding format in review.md. A polish request on UI the user wants changed is a build request and never reaches this file.
