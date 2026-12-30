# Changelog

## [0.20.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.19.0...v0.20.0) (2026-12-30)


### Features

* **review:** compare old and new behavior on the same inputs ([#287](https://github.com/LucasSantana-Dev/sharekit-profile/issues/287)) ([3003473](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3003473d4246149bf49be668935c7907ffe00d8e))
* **skills:** offer scoped LoreKite handoff and resume by explicit opt-in ([#297](https://github.com/LucasSantana-Dev/sharekit-profile/issues/297)) ([b86bf96](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b86bf960bfe994bd44c7f89dfd54ee9fad28eba3))
* **skills:** verify a cited memory.v1 decision across handoff and resume ([#298](https://github.com/LucasSantana-Dev/sharekit-profile/issues/298)) ([a464e75](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a464e75722ed92ede5de7b75ecea0b00cbd14305))


### Bug Fixes

* **handoff:** resume a mark only once when two hooks run together ([#303](https://github.com/LucasSantana-Dev/sharekit-profile/issues/303)) ([1a0e821](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1a0e8216b13c7f71067dfa6b52cd1b917df415b4))
* **hooks:** deduplicate startup context in active config ([#292](https://github.com/LucasSantana-Dev/sharekit-profile/issues/292)) ([773fdda](https://github.com/LucasSantana-Dev/sharekit-profile/commit/773fddaf5804f8948f143cde41ae1031457c41a1))
* **hooks:** monitor the configured sqlrecall index freshness ([#289](https://github.com/LucasSantana-Dev/sharekit-profile/issues/289)) ([efb2b6b](https://github.com/LucasSantana-Dev/sharekit-profile/commit/efb2b6b8934847cfa6b4838e9b4e15ea5c48137d))
* **hooks:** run hook Python in isolated mode ([#285](https://github.com/LucasSantana-Dev/sharekit-profile/issues/285)) ([b7060c8](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b7060c824c6a35da7dcd4c24241b7e3efcb0bc17))
* **hooks:** stop forcing cheap sessions to restart and price the 5.6 models ([#301](https://github.com/LucasSantana-Dev/sharekit-profile/issues/301)) ([a9a4346](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a9a4346a719d64034e14d4589e4c8189b1612ed6))
* **hooks:** support LoreKite and reject mixed context pack installations ([#296](https://github.com/LucasSantana-Dev/sharekit-profile/issues/296)) ([e2514fe](https://github.com/LucasSantana-Dev/sharekit-profile/commit/e2514fe282edf9b1d2cd0e7bb4c5a2115dc502cd))
* **hooks:** support opt-in packaged sqlrecall context packs ([#291](https://github.com/LucasSantana-Dev/sharekit-profile/issues/291)) ([b8b0d17](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b8b0d17d053783477d1052daf22b9574bcf34b74))
* **plugin:** bundle the classifier for optional SQLRecall context packs ([#294](https://github.com/LucasSantana-Dev/sharekit-profile/issues/294)) ([f403bdb](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f403bdb99f11a0b8371ae18ba1d2a957cbc55de3))
* **release:** keep sharekit profile version in sync ([#290](https://github.com/LucasSantana-Dev/sharekit-profile/issues/290)) ([e337fc5](https://github.com/LucasSantana-Dev/sharekit-profile/commit/e337fc579e33127ab216651cd91b34e53ca824ce))
* **review:** report incomplete comparisons as JSON ([#288](https://github.com/LucasSantana-Dev/sharekit-profile/issues/288)) ([3ad6354](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3ad6354d5dbee003b470b14a6c6a815118ae6c82))
* **skills:** read only what the next action needs when resuming a handoff ([#299](https://github.com/LucasSantana-Dev/sharekit-profile/issues/299)) ([f6f2cff](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f6f2cffe462d15794e6089b4e4039aa8c07e78e3))


### Performance Improvements

* **hooks:** inject a short form of the ADHD rules at session start ([#300](https://github.com/LucasSantana-Dev/sharekit-profile/issues/300)) ([fbd05be](https://github.com/LucasSantana-Dev/sharekit-profile/commit/fbd05be0092487f5519466055d1cd48597b70454))

## [0.19.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.18.0...v0.19.0) (2026-12-24)


### Features

* **hooks:** resume the handoff after /virar-sessao clears a session ([#282](https://github.com/LucasSantana-Dev/sharekit-profile/issues/282)) ([cdc14fd](https://github.com/LucasSantana-Dev/sharekit-profile/commit/cdc14fdb4071da5d300b1cc35cdc149ff34206a7))


### Bug Fixes

* **virar-sessao:** tell the owner a neutral message resumes a cleared session ([#284](https://github.com/LucasSantana-Dev/sharekit-profile/issues/284)) ([6efa39f](https://github.com/LucasSantana-Dev/sharekit-profile/commit/6efa39fceee4e11b1f9d047d2769826475948b9f))

## [0.18.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.17.0...v0.18.0) (2026-12-24)


### Features

* **hooks:** block long sessions instead of warning ([#275](https://github.com/LucasSantana-Dev/sharekit-profile/issues/275)) ([2967cf4](https://github.com/LucasSantana-Dev/sharekit-profile/commit/2967cf428bb6c9188f0965cae1242e70a2de9c8f))
* **virar-sessao:** clear the current session and resume its handoff ([#281](https://github.com/LucasSantana-Dev/sharekit-profile/issues/281)) ([bb6c4a0](https://github.com/LucasSantana-Dev/sharekit-profile/commit/bb6c4a0a910a60af4e789233d503ac9e743cc41a))


### Bug Fixes

* **hooks:** memory-scope-gate passava de 5s no Windows ([#251](https://github.com/LucasSantana-Dev/sharekit-profile/issues/251)) ([3d84364](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3d843647b53e5e7f5f903a39dcba057f9fbeb660))
* **repo-mode:** consult an optional machine-local override before the public rules ([#280](https://github.com/LucasSantana-Dev/sharekit-profile/issues/280)) ([8535fa6](https://github.com/LucasSantana-Dev/sharekit-profile/commit/8535fa6bf6ff98f125571a99e27875aa33b9414f))

## [0.17.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.16.0...v0.17.0) (2026-12-20)


### Features

* **hooks:** load the full ADHD rules at session start ([#277](https://github.com/LucasSantana-Dev/sharekit-profile/issues/277)) ([ecf6aa9](https://github.com/LucasSantana-Dev/sharekit-profile/commit/ecf6aa9c620c9ce719c94f8220c2b84ddc07b652))

## [0.16.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.15.0...v0.16.0) (2026-12-20)


### Features

* **gemini:** add portable Antigravity rules, hook adapter, and hooks.json ([#268](https://github.com/LucasSantana-Dev/sharekit-profile/issues/268)) ([f2e9f7a](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f2e9f7a5b830b5da6c744c4c68ad8e104cd2633a))
* **hooks:** make the author's personal rules an opt-in operator policy ([#272](https://github.com/LucasSantana-Dev/sharekit-profile/issues/272)) ([463e93e](https://github.com/LucasSantana-Dev/sharekit-profile/commit/463e93ecbd5136cd09a39896c298b0878a6d1b67))
* **repaint:** fold the design-system token pipeline and Stitch flow into repaint ([#266](https://github.com/LucasSantana-Dev/sharekit-profile/issues/266)) ([a548572](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a54857222884d1ca839b5d1af311f951d418eb1d))
* **skills:** publish i-have-adhd and virar-sessao in the public plugin ([#276](https://github.com/LucasSantana-Dev/sharekit-profile/issues/276)) ([b0599bd](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b0599bdb6823a125db11486a997835c9e857a4ff))


### Bug Fixes

* **hooks:** stop the secret and PR gates failing open on Windows ([#273](https://github.com/LucasSantana-Dev/sharekit-profile/issues/273)) ([5c1a251](https://github.com/LucasSantana-Dev/sharekit-profile/commit/5c1a251ba0439378f786331831dc2506cf58d492))
* **marketplace:** keep plugin versions on the release channel ([#271](https://github.com/LucasSantana-Dev/sharekit-profile/issues/271)) ([38e69bf](https://github.com/LucasSantana-Dev/sharekit-profile/commit/38e69bf2662ab5779f92e083250a1a62f2d1cf8f))
* **skills:** make plugin skills work without unshipped dependencies ([#274](https://github.com/LucasSantana-Dev/sharekit-profile/issues/274)) ([4fa5e65](https://github.com/LucasSantana-Dev/sharekit-profile/commit/4fa5e65bfb68dce2d6777babb367f771c0f765ee))


### Performance Improvements

* **harness:** point path rules at standards instead of [@import](https://github.com/import) ([#270](https://github.com/LucasSantana-Dev/sharekit-profile/issues/270)) ([1a20521](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1a20521a9cb2c2168b18cc52665a7d4118eab19d))


### Reverts

* restore the @~/.claude/standards/&lt;name&gt;.md line in each file. ([1a20521](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1a20521a9cb2c2168b18cc52665a7d4118eab19d))

## [0.15.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.14.1...v0.15.0) (2026-12-14)


### Features

* **harness:** ship path rules and operator scripts, sync them to ~/.claude ([#256](https://github.com/LucasSantana-Dev/sharekit-profile/issues/256)) ([56c8e3f](https://github.com/LucasSantana-Dev/sharekit-profile/commit/56c8e3f7805072384c522c7f6ee507151f7a9f5f))
* **skills:** publish identity-studio, repaint, logo-design and adr-write ([#252](https://github.com/LucasSantana-Dev/sharekit-profile/issues/252)) ([3c6d9fa](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3c6d9fa26fbe4c59ef57c36d631d02a327741304))
* **skills:** publish test-integrity-audit ([#258](https://github.com/LucasSantana-Dev/sharekit-profile/issues/258)) ([a6f37ef](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a6f37eff2c7a13d7ea6e69c8218a0a45beb40439))


### Bug Fixes

* **claude-md:** make the repo the single source of CLAUDE.md ([#253](https://github.com/LucasSantana-Dev/sharekit-profile/issues/253)) ([4af7a96](https://github.com/LucasSantana-Dev/sharekit-profile/commit/4af7a966de2d9613ee18933beb51ca5160c273e1))
* **gates:** skip skill eval fixtures in harness boundary check ([#228](https://github.com/LucasSantana-Dev/sharekit-profile/issues/228)) ([778dc04](https://github.com/LucasSantana-Dev/sharekit-profile/commit/778dc0480e1134e0573a136acab9026023642c49))
* harness refresh with working marketplace plugins and leaner context ([#248](https://github.com/LucasSantana-Dev/sharekit-profile/issues/248)) ([cb7906e](https://github.com/LucasSantana-Dev/sharekit-profile/commit/cb7906e488da4e360f94bb13a3ec5fcfd92037c3))
* **hooks:** cut check-stuck-loop latency on Windows and widen 2s timeouts ([#243](https://github.com/LucasSantana-Dev/sharekit-profile/issues/243)) ([c2bced4](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c2bced42f9412592cb68656a4c4242b31ead3f46))
* **hooks:** protect-files matches Windows backslash paths ([#255](https://github.com/LucasSantana-Dev/sharekit-profile/issues/255)) ([c0fffad](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c0fffadc144f34b29ae0808f2dc018a1e4a9aafd))
* **hooks:** resolve vitals RAG_ROOT under DEV_ROOT, not DEV_ROOT/Desenvolvimento ([#226](https://github.com/LucasSantana-Dev/sharekit-profile/issues/226)) ([adeac2c](https://github.com/LucasSantana-Dev/sharekit-profile/commit/adeac2c11ebbc31546b5712f0d582716276a0741))
* **hooks:** tighten check-stuck-loop exemptions and widen test-runner limit ([#244](https://github.com/LucasSantana-Dev/sharekit-profile/issues/244)) ([c4b3ba4](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c4b3ba4a7c187a4b3c06929d23f9e5480524acfa))
* **knowledge-loop:** copy project memory into the brain before push ([#242](https://github.com/LucasSantana-Dev/sharekit-profile/issues/242)) ([37a7653](https://github.com/LucasSantana-Dev/sharekit-profile/commit/37a7653cd91e09c67e6481b64e462b3dd6e612c3))
* **knowledge-loop:** push to the brain from cloud sessions ([#260](https://github.com/LucasSantana-Dev/sharekit-profile/issues/260)) ([4ff3126](https://github.com/LucasSantana-Dev/sharekit-profile/commit/4ff312605d68b70538fb79b5f9d587cd6062bc02))
* **repaint:** heading rhythm rules for tracking, word gap and title spacing ([#261](https://github.com/LucasSantana-Dev/sharekit-profile/issues/261)) ([23ae6c7](https://github.com/LucasSantana-Dev/sharekit-profile/commit/23ae6c7c5d04929b175d905e90b655d2b27d6063))
* **repo-mode:** stop git shortlog blocking on non-tty stdin ([#230](https://github.com/LucasSantana-Dev/sharekit-profile/issues/230)) ([648131f](https://github.com/LucasSantana-Dev/sharekit-profile/commit/648131ff449d1bbfd82e0dad3aba5833d5da6548))
* **scripts:** resolve the plugin zip output path before zipping ([#264](https://github.com/LucasSantana-Dev/sharekit-profile/issues/264)) ([1e26e0b](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1e26e0b77569fc2d62e5fc6c40fc4ab513abd08d))
* **skills:** drop angle brackets from skill descriptions ([#249](https://github.com/LucasSantana-Dev/sharekit-profile/issues/249)) ([cd6e1a3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/cd6e1a3a5ea03d9f33ef37a40d59b340f06ba277))

## [0.14.1](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.14.0...v0.14.1) (2026-10-03)


### Bug Fixes

* **ci:** guard release-please gate dispatch on prs_created, parse pr output in shell ([#218](https://github.com/LucasSantana-Dev/sharekit-profile/issues/218)) ([4247136](https://github.com/LucasSantana-Dev/sharekit-profile/commit/4247136ddfdb586ce2aaf03653f4b0f979a2cb6c))

## [0.14.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.13.0...v0.14.0) (2026-10-03)


### Features

* **skills:** ship grill-me and grill-with-docs ([#209](https://github.com/LucasSantana-Dev/sharekit-profile/issues/209)) ([#212](https://github.com/LucasSantana-Dev/sharekit-profile/issues/212)) ([7073ccd](https://github.com/LucasSantana-Dev/sharekit-profile/commit/7073ccdcaef494b4681b66d6d940ad93ac549955))


### Bug Fixes

* **hooks:** deploy-watch check never matched a watch ([#127](https://github.com/LucasSantana-Dev/sharekit-profile/issues/127)) ([#182](https://github.com/LucasSantana-Dev/sharekit-profile/issues/182)) ([1b69cd5](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1b69cd5711667e2ff95ff6b9118e3365e8f2aee4))
* **hooks:** resolve a working python and default DEV_ROOT ([#192](https://github.com/LucasSantana-Dev/sharekit-profile/issues/192), [#193](https://github.com/LucasSantana-Dev/sharekit-profile/issues/193)) ([#201](https://github.com/LucasSantana-Dev/sharekit-profile/issues/201)) ([6725467](https://github.com/LucasSantana-Dev/sharekit-profile/commit/6725467b656af144a26eda9a304b7bcca598a332))
* **hooks:** session-end-flush top_tools always empty ([#127](https://github.com/LucasSantana-Dev/sharekit-profile/issues/127)) ([#178](https://github.com/LucasSantana-Dev/sharekit-profile/issues/178)) ([8190c14](https://github.com/LucasSantana-Dev/sharekit-profile/commit/8190c14036b6541694943e52e3836390b20875aa))
* **install:** add .gitattributes, Windows hook shell docs, prerequisites and dependency preflight ([#194](https://github.com/LucasSantana-Dev/sharekit-profile/issues/194), [#195](https://github.com/LucasSantana-Dev/sharekit-profile/issues/195), [#196](https://github.com/LucasSantana-Dev/sharekit-profile/issues/196)) ([#200](https://github.com/LucasSantana-Dev/sharekit-profile/issues/200)) ([62b524c](https://github.com/LucasSantana-Dev/sharekit-profile/commit/62b524c31897b74008fbf8ca5912159a7a08feba))
* **profile:** mark grill skills optional, fall back to decision-griller ([#209](https://github.com/LucasSantana-Dev/sharekit-profile/issues/209)) ([#211](https://github.com/LucasSantana-Dev/sharekit-profile/issues/211)) ([3f644fd](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3f644fde7454146cd1ce9d4a0b257481e238f963))
* **profile:** mark optional assets, gate scheduler and storage wording by OS ([#197](https://github.com/LucasSantana-Dev/sharekit-profile/issues/197), [#198](https://github.com/LucasSantana-Dev/sharekit-profile/issues/198)) ([#199](https://github.com/LucasSantana-Dev/sharekit-profile/issues/199)) ([6894025](https://github.com/LucasSantana-Dev/sharekit-profile/commit/68940258fef8cc303a68f90fb54d4a93847c2160))
* **settings:** drop dead trajectory-log PostToolUse entry ([#214](https://github.com/LucasSantana-Dev/sharekit-profile/issues/214)) ([b400c43](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b400c43e9e4b45bb40f03ed860a498ce4a66928d))

## [0.13.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.12.0...v0.13.0) (2026-10-02)


### Features

* **brand:** new logo mark - fork-merge glyph ([b0ccdd2](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b0ccdd2302dd06e371745bd6bb689ceca77aad03))
* **brand:** new logo mark - fork-merge glyph (concept C3) ([f3a6650](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f3a6650cdff87da1de9f051c95987a5ec13f80ed))
* **handoff:** publica o script handoffs dentro da skill e porta handoff-writer ao esquema por sessao ([#173](https://github.com/LucasSantana-Dev/sharekit-profile/issues/173)) ([230dae9](https://github.com/LucasSantana-Dev/sharekit-profile/commit/230dae9cd0adfd5d3de01543c85c856b16627345))
* **hooks:** predictive constitution injection at UserPromptSubmit ([#145](https://github.com/LucasSantana-Dev/sharekit-profile/issues/145)) ([c9467f5](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c9467f515f9b3b8e3e6857f6edf6cb30549b5074))
* **hooks:** session-length-guard and token-lean session rules ([#171](https://github.com/LucasSantana-Dev/sharekit-profile/issues/171)) ([12f3d59](https://github.com/LucasSantana-Dev/sharekit-profile/commit/12f3d599b2aca427d309e6d3646ae10cd0f24b17))
* **memory:** client-scoped memory gate and client-offboard skill ([#163](https://github.com/LucasSantana-Dev/sharekit-profile/issues/163)) ([0be11ab](https://github.com/LucasSantana-Dev/sharekit-profile/commit/0be11aba6bf84533ca041e6629f0b2474a7c1fba))
* **profile:** um handoff por sessao, lista por repo e escolha no /resume ([#172](https://github.com/LucasSantana-Dev/sharekit-profile/issues/172)) ([a6235f8](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a6235f843b4aed3e9c5b2a2104105c7e6554c6c9))
* **site:** add measured-efficiency proof strip + real terminal demo GIF ([97cdbc1](https://github.com/LucasSantana-Dev/sharekit-profile/commit/97cdbc1ab9e2b6157073a3d6e2ced0c4dd5c9676))
* **site:** add measured-efficiency proof strip + real terminal demo GIF ([ae6d1f2](https://github.com/LucasSantana-Dev/sharekit-profile/commit/ae6d1f23012d45de33c2bee6c3c95697558f4fad))
* **site:** icon consistency fix + functional motion pass ([#139](https://github.com/LucasSantana-Dev/sharekit-profile/issues/139)) ([9e22827](https://github.com/LucasSantana-Dev/sharekit-profile/commit/9e22827529d51c3adab508a36ce9cd7d9b6c7d59))
* **skills:** add spec-driven-develop as default composite ([#152](https://github.com/LucasSantana-Dev/sharekit-profile/issues/152)) ([f0e4237](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f0e423797b6f2803acc7e13d71544b86b3f321d8))


### Bug Fixes

* bash-3.2 declare -A crash risk in claude/hooks/ ([#140](https://github.com/LucasSantana-Dev/sharekit-profile/issues/140)) ([5ceb181](https://github.com/LucasSantana-Dev/sharekit-profile/commit/5ceb18138e2a4af1cbab12affe24d32b1096b16d))
* **brand:** consolidate site branding from Agent OS to sharekit ([ec95bee](https://github.com/LucasSantana-Dev/sharekit-profile/commit/ec95bee79bcdf5157d79fbb5856daeaf3d54ea11))
* **brand:** consolidate site branding from Agent OS to sharekit ([090d907](https://github.com/LucasSantana-Dev/sharekit-profile/commit/090d9076ef9d937937273d19772031e95a9d8209))
* **client-offboard:** make init safe to re-run ([#167](https://github.com/LucasSantana-Dev/sharekit-profile/issues/167)) ([f7165c2](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f7165c2adea321fa654674d1a9bd3266cb667582))
* complete per-client memory setup on a fresh machine ([#166](https://github.com/LucasSantana-Dev/sharekit-profile/issues/166)) ([48971f9](https://github.com/LucasSantana-Dev/sharekit-profile/commit/48971f9e568590add287247801133c4b1d4f64f5))
* **design:** repaint hero/guide - kill gradient tells, add SEO metadata ([01463f6](https://github.com/LucasSantana-Dev/sharekit-profile/commit/01463f6f7b51a680310d9089d917448e828de01c))
* **design:** repaint landing/guide page - kill gradient tells, add SEO ([f4702b3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f4702b307b222c80086b8bf8094714289a0ee22d))
* **hooks:** count the + force marker only in refspec position ([#158](https://github.com/LucasSantana-Dev/sharekit-profile/issues/158)) ([3ca91fc](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3ca91fcb23807a0988fd4c7a47f4ad2bf12e2e65))
* **hooks:** portability for stock macOS bash 3.2 and Linux, publish canonical PR halt gate ([#168](https://github.com/LucasSantana-Dev/sharekit-profile/issues/168)) ([354e682](https://github.com/LucasSantana-Dev/sharekit-profile/commit/354e682054c88402d088c88ccae2ee12e5923224))
* **hooks:** stop reading quoted mentions of a push as real pushes ([#159](https://github.com/LucasSantana-Dev/sharekit-profile/issues/159)) ([b99c340](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b99c340b3a1db16281d284556177f9d999ef5b41))
* **hooks:** treat a newline as a command separator ([#160](https://github.com/LucasSantana-Dev/sharekit-profile/issues/160)) ([e752513](https://github.com/LucasSantana-Dev/sharekit-profile/commit/e752513ff1c822adb0ad56506bbd0780004e8a61))
* **privacy:** sanitize personal project references and absolute paths ([#153](https://github.com/LucasSantana-Dev/sharekit-profile/issues/153)) ([9bdc854](https://github.com/LucasSantana-Dev/sharekit-profile/commit/9bdc8546f8a9597df5496ce470acbfbd14a0a2c6))

## [0.12.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.11.0...v0.12.0) (2026-08-04)


### Features

* **hooks:** wire OmniRoute secret-detection utilities into block-secret-reads.sh ([872f1b3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/872f1b3c0c8a3c5a55790310e7c7128f4b2ee461))
* **hooks:** wire OmniRoute secret-detection utilities into block-secret-reads.sh ([5c76884](https://github.com/LucasSantana-Dev/sharekit-profile/commit/5c76884981ee90a5d19cbe97d847495801cfa557))
* **opencode:** add OmniRoute as optional local provider ([b8737b3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/b8737b3a80a4f018a9ba7bafdcc8740d1288f8ed))
* **opencode:** add OmniRoute as optional local provider ([a2dd135](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a2dd13591343893118423c8e7489f67f26aa6fd6))
* product hardening — license, governance positioning, docs accuracy fixes, GTM plan ([7c7ae0c](https://github.com/LucasSantana-Dev/sharekit-profile/commit/7c7ae0cf106738371dce4822e38ceb81eee1adec))
* product hardening — license, governance positioning, docs accuracy, GTM plan ([8831231](https://github.com/LucasSantana-Dev/sharekit-profile/commit/8831231546e7a850b118fb27785b4a8586ce37ed))


### Bug Fixes

* **catalog:** add 4 curated-but-undisplayed skills to index.html, warn on drift ([#119](https://github.com/LucasSantana-Dev/sharekit-profile/issues/119)) ([f90f907](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f90f907ac4b946bb8f61739493d91b618abf1e25)), closes [#110](https://github.com/LucasSantana-Dev/sharekit-profile/issues/110)
* **catalog:** gitignore .DS_Store, fix stale frontend routing, document hook wiring ([#118](https://github.com/LucasSantana-Dev/sharekit-profile/issues/118)) ([7ea4156](https://github.com/LucasSantana-Dev/sharekit-profile/commit/7ea415626eb6df34e6cac12d2d2376387e0f6897)), closes [#111](https://github.com/LucasSantana-Dev/sharekit-profile/issues/111)
* **docs:** address CodeRabbit review on PR [#132](https://github.com/LucasSantana-Dev/sharekit-profile/issues/132) ([ef40e44](https://github.com/LucasSantana-Dev/sharekit-profile/commit/ef40e446678e38f4520984bb3a3f2d32cbd6c849))
* **harness:** auto-heal manifest fingerprint drift in pre-commit ([#116](https://github.com/LucasSantana-Dev/sharekit-profile/issues/116)) ([5536703](https://github.com/LucasSantana-Dev/sharekit-profile/commit/55367036de6822cdce4fd34b8fc28e51e5ca2c29))
* **hooks:** address CodeRabbit findings on secret-detection utilities ([82afb44](https://github.com/LucasSantana-Dev/sharekit-profile/commit/82afb44941ba2a7b22a0b4732e4540c13036ea8a))
* **hooks:** make tool-shortlist.sh bash-3.2-safe ([8fa7085](https://github.com/LucasSantana-Dev/sharekit-profile/commit/8fa70857bb4eb24db80b0fb029a2a034cd2dd4bf))

## [0.11.0](https://github.com/LucasSantana-Dev/sharekit-profile/compare/v0.10.0...v0.11.0) (2026-07-31)


### Features

* add 76 missing skills — ponytail suite, writing, rag, planning, quality, and more (234 total) ([7173367](https://github.com/LucasSantana-Dev/sharekit-profile/commit/71733678aa39728fca2e223555c83381672d61ad))
* add bootstrap-project skill (66 skills); v0.8.0 — Megabrain new-project bootstrap ([210a19a](https://github.com/LucasSantana-Dev/sharekit-profile/commit/210a19aaf7a280777cb5b973a6a215f2818a65cb))
* add harness governance patterns from SAW + ruflo research ([#2](https://github.com/LucasSantana-Dev/sharekit-profile/issues/2)) ([29ed1ca](https://github.com/LucasSantana-Dev/sharekit-profile/commit/29ed1cab1eb0ac0a8ebe0af78e73114fba4a3535))
* add Megabrain methodology — one-vault-for-all-projects (v0.5.0) ([9d18b90](https://github.com/LucasSantana-Dev/sharekit-profile/commit/9d18b904009b3a0c3902dbd01b3a7519edd7adfb))
* add memory-structure template + 5 session/RAG skills (v0.3.0) ([a363c6d](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a363c6d8739b45195a53695061c53d36522aa52b))
* complete core skill set in profile (+route +13 core: plan/loop/orchestrate/dispatch/handoff/ship/secure/…); fix bootstrap-project path leak; 80 skills v0.9.0 ([045b2a3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/045b2a3da50b6dd3ce66377b082da113da88fcdf))
* curation allowlist (curated-skills.txt, 90 skills) — sync-sharekit-profile now syncs only these (ADR-0039/F1) ([89528c3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/89528c3d7b1a8f75b1cd5444f45cd705f581ce36))
* custom domain + complete skill docs (22 categories) ([8e066bf](https://github.com/LucasSantana-Dev/sharekit-profile/commit/8e066bf4dbe62adac59c41f030c9424887f689be))
* **enterprise:** config precedence contract, identity gate, attribution policy ([#81](https://github.com/LucasSantana-Dev/sharekit-profile/issues/81)) ([129de55](https://github.com/LucasSantana-Dev/sharekit-profile/commit/129de556c9f5b1d21457aa000236408c0f6f7aa1))
* **enterprise:** eval-gate CI, OWASP threat model, transcript scanning (batch 2) ([#82](https://github.com/LucasSantana-Dev/sharekit-profile/issues/82)) ([fafa930](https://github.com/LucasSantana-Dev/sharekit-profile/commit/fafa93084dfc2bfed1f1e16ec871553667b38e4f))
* **enterprise:** marketplace packaging, supply-chain scan, managed-settings generator ([#83](https://github.com/LucasSantana-Dev/sharekit-profile/issues/83)) ([1913df9](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1913df90590b7708bb9dbc56195ae7399de0fba7))
* **enterprise:** memory scopes, llm-policy, policy.d fragments (batch 4) ([#86](https://github.com/LucasSantana-Dev/sharekit-profile/issues/86)) ([1a55589](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1a55589a43acc5672facf8e44a82875b5585c9e5))
* **enterprise:** memory-promote skill, gateway mapping, held-out eval recipe ([#87](https://github.com/LucasSantana-Dev/sharekit-profile/issues/87)) ([e295435](https://github.com/LucasSantana-Dev/sharekit-profile/commit/e29543505ad565522868cb25383496039e3b4281))
* **enterprise:** specs template, AC-coverage gate, per-skill eval fixtures ([#88](https://github.com/LucasSantana-Dev/sharekit-profile/issues/88)) ([22f20ec](https://github.com/LucasSantana-Dev/sharekit-profile/commit/22f20ecb2e3eaf8df987bc69bb406ec9f965d6ac))
* **guide:** replace emoji with forgekit-style SVG line icons ([fc48c78](https://github.com/LucasSantana-Dev/sharekit-profile/commit/fc48c78cf5471c4704eedeb064822e6e0e0db0cb))
* **harness:** ADR-0001 wave 1 — gate fixes, session-lock, gitleaks, live telemetry ([#25](https://github.com/LucasSantana-Dev/sharekit-profile/issues/25)) ([72e10fe](https://github.com/LucasSantana-Dev/sharekit-profile/commit/72e10feeae8e9435a69789bd7a9d39dc77875f24))
* **harness:** ADR-0001 wave 2 — shellcheck gate + bats test suite ([#26](https://github.com/LucasSantana-Dev/sharekit-profile/issues/26)) ([3fce101](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3fce1017658e2c9273f8556774e4b0a902986176))
* **harness:** ADR-0001 wave 3 — flywheel safety contract (C1) enforcement ([#27](https://github.com/LucasSantana-Dev/sharekit-profile/issues/27)) ([2c8c829](https://github.com/LucasSantana-Dev/sharekit-profile/commit/2c8c8296afcbb9684211d801a21483fea881c2e8))
* **harness:** enforcement layer + self-improvement flywheel (P0) ([#3](https://github.com/LucasSantana-Dev/sharekit-profile/issues/3)) ([f3bc1e1](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f3bc1e180db4f39500bbee6080aee9c8c14e0af1))
* **harness:** evaluate/optimize half of the self-improvement flywheel (P1) ([#4](https://github.com/LucasSantana-Dev/sharekit-profile/issues/4)) ([1d28f48](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1d28f48ceb90b2788064eae1607006d61ba1082a))
* **harness:** exercise the flywheel + P3 context hooks (P3) ([#9](https://github.com/LucasSantana-Dev/sharekit-profile/issues/9)) ([4a1b0b3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/4a1b0b3e112e7a51756e9b98b3590c9247d7a986))
* **harness:** optimize half of the self-improvement flywheel (P2) ([#5](https://github.com/LucasSantana-Dev/sharekit-profile/issues/5)) ([c8f2638](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c8f2638e3b2bfc5ed39817f9bf863902fe7e3ecd))
* **harness:** P3 eval-bench — concrete task catalog + held-out split ([#11](https://github.com/LucasSantana-Dev/sharekit-profile/issues/11)) ([c6d928d](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c6d928d3c2c02362bcd890f138202df0ab389554))
* **harness:** P4 convergent cross-cutting patterns ([#10](https://github.com/LucasSantana-Dev/sharekit-profile/issues/10)) ([1710714](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1710714b0ecad4786e0f9adac47670f37e527ceb))
* **harness:** P5 target self-improving architecture ([#8](https://github.com/LucasSantana-Dev/sharekit-profile/issues/8)) ([79be857](https://github.com/LucasSantana-Dev/sharekit-profile/commit/79be857ab45e15a3316922d2f6ecb6ad9c8b3d8a))
* **harness:** P6 operational phase — flywheel runs in production ([#12](https://github.com/LucasSantana-Dev/sharekit-profile/issues/12)) ([9ec8126](https://github.com/LucasSantana-Dev/sharekit-profile/commit/9ec8126254fbe5bd586167d49386123ec9c11593))
* **harness:** P7 close-the-loop — isolated candidate gating + deploy-watch wiring ([#13](https://github.com/LucasSantana-Dev/sharekit-profile/issues/13)) ([902e8b8](https://github.com/LucasSantana-Dev/sharekit-profile/commit/902e8b8a4ded2edbc20f0b1feec798beaf4ae354))
* initial sharekit profile for lucassantana ([1ace1b7](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1ace1b72d9b0132acc42131bc707315297fe0d58))
* memory-eval gate — measurable retrieval, catch silent rot (v0.6.0) ([5a404c2](https://github.com/LucasSantana-Dev/sharekit-profile/commit/5a404c2d4d700ad43e442cd4736f458ee1671e6d))
* **profile:** curate 4 heavily-used skills — parallel-work-coordinator, audit-deep, backlog, research-and-decide (45 total) ([6a7ea2c](https://github.com/LucasSantana-Dev/sharekit-profile/commit/6a7ea2c48305fdcb5f6ebe5884a67f9e5e6032dd))
* **profile:** curate efficiency-advisor (46 total) ([7bd1dcd](https://github.com/LucasSantana-Dev/sharekit-profile/commit/7bd1dcd75655d85658b2c94a84cb6ebf68d002a0))
* **profile:** curation allowlist for agents/hooks/standards (ADR-0062) ([#57](https://github.com/LucasSantana-Dev/sharekit-profile/issues/57)) ([ed36ec6](https://github.com/LucasSantana-Dev/sharekit-profile/commit/ed36ec6d301a9db6efd24f3d01bbb02c75da3597))
* **profile:** triggers frontmatter for 28 skills, graphify SKILL.md dedup (440-&gt;97 lines), skill-validate reads YAML list fields — 2026-07-09 ([0e2d7a3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/0e2d7a3d91acfd121f17ac0495d39072967b76ba))
* PT/EN lang toggle + 36 plugin skills (270 total) ([3579cbb](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3579cbbc1b1a92c2e081743b31b5296e36eace8d))
* publish full workflow profile — operator CLAUDE.md + 55 portable skills ([1c0d4f5](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1c0d4f56a4d5d4a9121d15d13b30242770244a57))
* **review:** CI-native review pack ([#95](https://github.com/LucasSantana-Dev/sharekit-profile/issues/95)) ([15fc99f](https://github.com/LucasSantana-Dev/sharekit-profile/commit/15fc99f03b71cffad6bcf57cfce509c2f1484d0c))
* **site:** add sharekit install tutorial to the guide ([#35](https://github.com/LucasSantana-Dev/sharekit-profile/issues/35)) ([a368a9a](https://github.com/LucasSantana-Dev/sharekit-profile/commit/a368a9af0efc87bf5bcbdc8fb07514b298bdceca))
* **site:** curated-portfolio drift-guard + reconcile stale entries (ADR-0042) ([e733836](https://github.com/LucasSantana-Dev/sharekit-profile/commit/e73383643d167da022004c614a26308763797742))
* **skills:** add bootstrap-project to distributable profile ([#34](https://github.com/LucasSantana-Dev/sharekit-profile/issues/34)) ([7f1a6ae](https://github.com/LucasSantana-Dev/sharekit-profile/commit/7f1a6ae544c501a18a79fce626eb6d0331c6e0fb))
* **skills:** ads skill + dangling-reference repair + harness routing contract ([#22](https://github.com/LucasSantana-Dev/sharekit-profile/issues/22)) ([f28d465](https://github.com/LucasSantana-Dev/sharekit-profile/commit/f28d465ea2ba63b6a6b4396665b3c668c1e17dfc))
* **team:** de-solo the package (team-expansion Phase 1) ([#89](https://github.com/LucasSantana-Dev/sharekit-profile/issues/89)) ([35aeaa1](https://github.com/LucasSantana-Dev/sharekit-profile/commit/35aeaa13032cbac867a23e4d27b4be824cc28037))
* **team:** dual-emit CLAUDE.md + local-only adoption panel ([#96](https://github.com/LucasSantana-Dev/sharekit-profile/issues/96)) ([bbaa5c4](https://github.com/LucasSantana-Dev/sharekit-profile/commit/bbaa5c41f6bc14216a7e4b7d9b281a51f1911699))
* **team:** git-backed team memory vault (Phase 5) ([#93](https://github.com/LucasSantana-Dev/sharekit-profile/issues/93)) ([bc9d5a3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/bc9d5a38930d93c023f85bf50c4a9f77f9fa147e))
* **team:** install/update path with stable/latest channels (Phase 3) ([#91](https://github.com/LucasSantana-Dev/sharekit-profile/issues/91)) ([1cfce6f](https://github.com/LucasSantana-Dev/sharekit-profile/commit/1cfce6f103427de04be9ec26803209afd990c688))
* **team:** onboarding kit (team-expansion Phase 2) ([#90](https://github.com/LucasSantana-Dev/sharekit-profile/issues/90)) ([ae084ab](https://github.com/LucasSantana-Dev/sharekit-profile/commit/ae084ab15fbfcd03d09727c7e0f528adfdf6684a))
* **team:** spec-anchored lifecycle + config size caps (Phases 6+7) ([#94](https://github.com/LucasSantana-Dev/sharekit-profile/issues/94)) ([cf80c4a](https://github.com/LucasSantana-Dev/sharekit-profile/commit/cf80c4ad575cb971adde66ebe64ada92d67091b7))
* visual harness reference — index.html + structured docs + GitHub Pages ([611d600](https://github.com/LucasSantana-Dev/sharekit-profile/commit/611d6004937bac206768f9f0a3c14b97cc49b6dd))
* zero-setup generic memory system (v0.4.0) ([188d3e9](https://github.com/LucasSantana-Dev/sharekit-profile/commit/188d3e94d2a3f76b1803e47df08ac7812e7a2667))


### Bug Fixes

* **ci:** align TC_AGENTS regex with tc-agents id attribute ([789a8e1](https://github.com/LucasSantana-Dev/sharekit-profile/commit/789a8e1c0956d52a3c6db5440ec108a49f5cbf26))
* **ci:** install ripgrep+fd in pages deploy — check-catalog.sh broke on rg-less runner since the grep-&gt;rg conversion (PR [#19](https://github.com/LucasSantana-Dev/sharekit-profile/issues/19)); every Pages deploy failed since, leaving harness.lucassantana.tech stale ([#31](https://github.com/LucasSantana-Dev/sharekit-profile/issues/31)) ([95243fb](https://github.com/LucasSantana-Dev/sharekit-profile/commit/95243fbe0932fbf31d2df3e557ff93245e199747))
* collapse YAML block scalar descriptions to single-line plain strings ([#14](https://github.com/LucasSantana-Dev/sharekit-profile/issues/14)) ([1129675](https://github.com/LucasSantana-Dev/sharekit-profile/commit/11296755251ee828cfd4f725f636b9fb78697647))
* **dep-sweep:** resolve 3 cross-skill contract inconsistencies ([#54](https://github.com/LucasSantana-Dev/sharekit-profile/issues/54)) ([c35fe9c](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c35fe9c79b29b89abda9005652cc4279c8f26c7a))
* full mobile responsiveness — bottom tab bar, category pills, synced search/filter ([2036681](https://github.com/LucasSantana-Dev/sharekit-profile/commit/2036681b46495025d0ef82c1951097067f0993c4))
* **gates:** skill-validate handles YAML block-scalar descriptions; scrub project paths from skill doc examples ([fa00eca](https://github.com/LucasSantana-Dev/sharekit-profile/commit/fa00eca1d2f3dbebf4bb0665147c6b820d57c2d7))
* harness-vitals mount-guard bug + claude/hooks CI coverage ([#51](https://github.com/LucasSantana-Dev/sharekit-profile/issues/51)) ([8d6c325](https://github.com/LucasSantana-Dev/sharekit-profile/commit/8d6c325c9e3602e70a077f6e9bcda49ac4771a27))
* **hooks:** register hooks via $HOME/.claude/hooks, not CLAUDE_PROJECT_DIR ([#40](https://github.com/LucasSantana-Dev/sharekit-profile/issues/40)) ([629cf9e](https://github.com/LucasSantana-Dev/sharekit-profile/commit/629cf9e34e401f3bc02eb34357c8331640d30549))
* **hooks:** wire skill-validate into pre-commit, extract shared lib, clarify cycle.sh autonomy ([#21](https://github.com/LucasSantana-Dev/sharekit-profile/issues/21)) ([c367079](https://github.com/LucasSantana-Dev/sharekit-profile/commit/c3670791b21c1e86407a28727533070b85e16266))
* **profile:** add 3 curated skills missing from SKILLS array (adt-rag-drift, rag-curate, sync-memories) — index.html was never regenerated by sync, hand-maintained since inception; 38 -&gt; 41 ([ea83f84](https://github.com/LucasSantana-Dev/sharekit-profile/commit/ea83f84d23dd42f8e7cc79e1ee055f7c9ea9f676))
* **profile:** sanitize private project names in standards/decisions/ ([#56](https://github.com/LucasSantana-Dev/sharekit-profile/issues/56)) ([2d15d29](https://github.com/LucasSantana-Dev/sharekit-profile/commit/2d15d29dfeb35c77a009c93caa17e590dd7c7416))
* **profile:** unpublish frontend-design + impeccable (retired 2026-07-16) ([#58](https://github.com/LucasSantana-Dev/sharekit-profile/issues/58)) ([83ec4d0](https://github.com/LucasSantana-Dev/sharekit-profile/commit/83ec4d03229ae5e643223659002aa118bb472b0e))
* **recall:** hardcoded path deferred from PR [#48](https://github.com/LucasSantana-Dev/sharekit-profile/issues/48) ([#52](https://github.com/LucasSantana-Dev/sharekit-profile/issues/52)) ([7614586](https://github.com/LucasSantana-Dev/sharekit-profile/commit/7614586ea16a224500bebf333e6d454a852233f1))
* **sharekit.toml:** correct portable skill count from 80 to 50 ([#55](https://github.com/LucasSantana-Dev/sharekit-profile/issues/55)) ([bf97d2b](https://github.com/LucasSantana-Dev/sharekit-profile/commit/bf97d2bcebfb5b7c0f440466ba3ae705de9b99e7))
* **site:** catalog counts 47/13 -&gt; 45/12 to match SKILLS array ([#98](https://github.com/LucasSantana-Dev/sharekit-profile/issues/98)) ([075ddc3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/075ddc360b6434ca3b52c3036c7402dd1c5c4d83))
* **site:** expandable skill descriptions in catalog ([#41](https://github.com/LucasSantana-Dev/sharekit-profile/issues/41)) ([e93423d](https://github.com/LucasSantana-Dev/sharekit-profile/commit/e93423d8575b2c98b8da93d7d8af1f8a2641e429))
* **site:** remove deleted agent-dispatch from catalog + correct counts ([d729ab3](https://github.com/LucasSantana-Dev/sharekit-profile/commit/d729ab343685b0cca8df12fd4f546244ef011394))
* **site:** Update harness catalog to 50 active skills ([#18](https://github.com/LucasSantana-Dev/sharekit-profile/issues/18)) ([573856d](https://github.com/LucasSantana-Dev/sharekit-profile/commit/573856d4aa2b44f91173d32693e32f221a106b70))
* **skills:** generalize model-tier vocabulary in 3 curated skills ([#60](https://github.com/LucasSantana-Dev/sharekit-profile/issues/60)) ([21a8fb1](https://github.com/LucasSantana-Dev/sharekit-profile/commit/21a8fb1d4ca8c1c0072dfc175436d48506651776))
* **skills:** restore sync-memories, correct README archived-skill references ([#23](https://github.com/LucasSantana-Dev/sharekit-profile/issues/23)) ([938c4e2](https://github.com/LucasSantana-Dev/sharekit-profile/commit/938c4e2317e29bcc4cec4fe2842b00fc140908bd))
* switch harness-vitals mount-guard to directory-existence check ([#53](https://github.com/LucasSantana-Dev/sharekit-profile/issues/53)) ([3f0139d](https://github.com/LucasSantana-Dev/sharekit-profile/commit/3f0139d391c5a92cbc734bbd4a796f2cc5de5e76))
