# Motion lens (review mode only)

Precedence: the project's own tokens win, then repaint's tokens (SKILL.md Gate 3: 120 / 200 / 320ms, no bounce), then the values in this file. A value here is a reference for review, not a new default, and build mode never reads this file. Where a number below differs from repaint's tokens (a 125ms tooltip against the 120ms token, a spring with bounce against "no bounce"), keep the number in the report as the reference and let the precedence order decide whether it is a finding.

Use it when the request asks for a verdict on motion ("review the animations", "does this feel right", "audit the transitions"). Severities follow review.md. A motion finding is major when it makes the interface feel slow or broken, misleads, drops frames or ignores reduced motion. Otherwise it is minor. Never critical on its own.

Source: re-expressed from the MIT-licensed emil-design-eng skill by Emil Kowalski and from a retired internal standards file derived from it. Commits and licence are in NOTICE.md.

## 1. Should it move at all

Judge by how often the user sees it.

| Frequency | Verdict |
| --- | --- |
| Hundreds of times a day (shortcuts, command palette toggle) | No motion. Motion on a keyboard-initiated action is major. |
| Tens of times a day (hover effects, list navigation) | Remove or cut hard |
| Occasional (modal, drawer, toast) | Standard motion |
| Rare or first-time (onboarding, celebration) | Delight is allowed |

A valid reason is one of: spatial consistency, state indication, explanation, feedback, or avoiding a jarring pop. "It looks good" on something seen often is not a reason. When unsure, the strongest fix is to delete the motion.

## 2. Easing

- Entering or leaving the screen: ease-out. Moving or morphing while on screen: ease-in-out. Hover and colour change: plain ease. Constant motion (marquee, progress): linear. Default: ease-out.
- `ease-in` on a UI interaction is major: it spends the first frames moving slowly, exactly when the user is watching. Ease-out at 200ms feels quicker than ease-in at 200ms.
- Built-in CSS keywords are weak for a deliberate animation. Reference curves: ease-out `cubic-bezier(0.23, 1, 0.32, 1)`, ease-in-out `cubic-bezier(0.77, 0, 0.175, 1)`, drawer `cubic-bezier(0.32, 0.72, 0, 1)`. Pick a variant from a curve library rather than hand-rolling one.

## 3. Duration

| Element | Reference |
| --- | --- |
| Button press feedback | 100 to 160ms |
| Tooltip, small popover | 125 to 200ms |
| Dropdown, select | 150 to 250ms |
| Modal, drawer, sheet | 200 to 500ms |
| Toast | about 400ms with plain ease (slightly slow and soft on purpose, to read as elegant) |
| Marketing or explanatory sequence | may run longer |

Ordinary UI stays under 300ms; modals, drawers, sheets and toasts are the exceptions above. A 180ms dropdown feels more responsive than a 400ms one. A fast-spinning spinner makes the same wait feel shorter.

## 4. Physicality and entries

- Never start from `scale(0)`. Start at 0.9 to 0.97 with opacity 0. Modals are exempt only from the origin rule below, not from this one.
- Popovers, dropdowns and tooltips scale from their trigger: `transform-origin` from the headless library's variable (`--radix-popover-content-transform-origin`, or `--transform-origin` in Base UI). A centred origin on a trigger-anchored element is a finding. Modals keep a centred origin.
- Press feedback: `scale(0.97)` on `:active` (range 0.95 to 0.98), about 160ms ease-out. It applies to any pressable element.
- Tooltips: delay before the first one opens, but once one is open its neighbours open at once with no animation (duration 0). Typical tooltip: 125ms, scale from 0.97, opacity from 0, origin at the trigger. A toolbar where every tooltip repeats its delay and animation feels slow.
- Entry without JavaScript: `@starting-style` holds the from-state (for a toast, opacity 0 and `translateY(100%)`) beside the normal transition. Where support is not enough, fall back to a mounted flag set after first render and exposed as a data attribute. A mount effect used only to trigger an entry, in a project that already ships `@starting-style`, is a minor finding.
- Percent translations are relative to the element's own size, so `translateY(100%)` hides a drawer or toast whatever its height. Prefer them to hard-coded pixels.
- Button content swap (label to spinner, label to "Saved"): fade the old content out and the new in over about 200ms with ease, and add `filter: blur(2px)` plus opacity near 0.7 during the swap so two overlapping states read as one change. Keep the press scale on the button itself, not on the swapping content.
- A crossfade that still looks like two stacked objects after easing and duration are right gets 2px of blur while it runs. Keep blur under 20px, because heavy blur is costly in Safari.

## 5. Interruptibility and asymmetry

- Transitions retarget from the current value when interrupted; keyframes restart from zero. Anything triggered quickly or reversible (toasts being added, toggles, drawers) needs transitions or springs. Keyframes on such an element are major. Keyframes are for one-shot staged sequences.
- Asymmetric timing: slow where the user is deciding, fast where the system answers. A hold-to-confirm overlay fills over about 2s linear and snaps back in about 200ms ease-out. Equal enter and exit speed on a press-and-release interaction is a finding. For ordinary overlays make the exit shorter than the enter (for example 250ms in, 200ms out).
- Stagger a group entrance with 30 to 80ms between items, optionally uneven (0, 50, 90, 120ms). Longer gaps feel slow. Stagger is decoration: never block interaction while it plays. Everything arriving at the same instant where a stagger belongs is minor.

## 6. Springs

Use a spring for drag with momentum, interruptible gestures and elements meant to feel alive. A spring has no fixed duration and keeps its velocity when interrupted.

- Simple form: `{ type: "spring", duration: 0.5, bounce: 0.2 }`. Physical form: `{ mass: 1, stiffness: 100, damping: 10 }`.
- Bounce stays at 0.1 to 0.3 where used, and is mostly for drag-to-dismiss and playful surfaces. In a product register with repaint's no-bounce token, any bounce above 0 is a finding by precedence.
- Tying a value straight to the pointer feels mechanical; smoothing it through a spring gives momentum. Do that only for decorative motion. A functional readout (a chart in a banking app) should not be smoothed.

## 7. Performance

- Animate `transform` and `opacity` only. Animating width, height, margin, padding, top or left is major when an easy transform exists.
- Never transition `all`. Name the properties.
- Do not drive many children from a CSS variable changed on their parent during a drag: every child restyles. Write the transform on the element that moves.
- CSS animation on transform and opacity runs off the main thread and stays smooth while the page loads or scripts run. JavaScript animation frames stutter then. Use CSS for predetermined motion and JS or springs for dynamic motion.
- Version check for Motion (formerly Framer Motion): its `x`, `y`, `scale` and `rotate` shorthands are compositor-accelerated from 14.2, and run on the main thread before it. On an older version, or for layout animations (`layout`, `layoutId`), `transformTemplate`, `onUpdate`, drag inertia and values driven every frame, use a full `transform` string or CSS when the page is busy during the animation. Read the installed version before flagging.
- For programmatic motion with CSS performance use the Web Animations API (compositor-friendly, interruptible, no library).
- `clip-path: inset()` animates cheaply and covers scroll reveals, hold-to-confirm fills, tab-highlight swaps (clone the tab list, clip the active copy) and comparison sliders.

## 8. Gestures

- Dismiss on velocity as well as distance: distance divided by elapsed ms above about 0.11 should be enough for a flick.
- Past a natural edge, move less the further the pointer goes (friction), not an invisible wall.
- Capture the pointer once a drag starts, and ignore extra touch points while dragging.
- Judge gestures on a real device, not a resized desktop window.

## 9. Accessibility

- Reduced motion means gentler, not zero: keep opacity and colour changes that help comprehension and drop movement and position changes. A global kill that also removes useful feedback is a finding. Missing the media query on movement is major.
- Hover motion sits behind `@media (hover: hover) and (pointer: fine)`, because touch fires hover on tap.
- Every animated state change also has a static cue (colour, icon, label). Motion is never the only channel.

## 10. Cohesion and how to check

Match the motion to the product's personality: a dashboard stays crisp, a playful surface may bounce, and a component's easing, duration and look should agree. Fit one motion family across the surface.

To judge by eye: replay at 2 to 5 times duration or at 10% in the browser's animation panel, step frame by frame to see coordinated properties drift apart, and look again on another day. Without a render, write "not verified" for feel claims.

## 11. Order of fixes

Prefer the earliest that works: delete the motion; shorten or shrink it; fix the easing; fix origin and start scale; make it interruptible; move it to compositor properties; make timing asymmetric; add polish (blur, stagger, `@starting-style`, spring); then reduced-motion, hover gating and cohesion.

## 12. Report shape

One row per issue in review.md's finding format, citing `file:line`, with the current value, the replacement and the reason. Group by impact: feel-breaking, simplifications missed, performance, interruptibility and timing, origin and cohesion, accessibility.
