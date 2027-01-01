# Changelog

## [0.2.13] - 2026-12-31

### Fixed
- Call the public `Legion::LLM.chat` entry point directly for Conflict and Moral Reasoning. Preserve caller metadata and explicitly disable debate without depending on the incompatible LLM helper wrapper.
- Leave the canonical registered-tool path available. Social still accepts only a final, tool-free assistant response before applying its existing local parsing and refusal rules.

### Dependencies
- Require the published `legion-llm` 0.16.41 direct canonical chat contract instead of the unpublished 0.16.62 helper keyword API. Development and pull-request checks now resolve that core dependency from RubyGems.

## [0.2.12] - 2026-12-31

### Changed
- Keep local consent and legacy trust persistence on genuine named Data models with no connection passing or transactions; require legion-data 1.11.24.
- Preserve legacy trust rows until writes are acknowledged, remove only unchanged observed rows, and surface partial migration failures.
- Add native business-operation diagnostics and explicit local-only component policies while retaining existing runner operations and local actors.
- Remove explicit non-runner method privacy while preserving positional and keyword call contracts.

## [0.2.11] - 2026-12-31

### Fixed
- Evict only excess conflict records, retaining the existing cap and expiry window while removing the oldest resolved records before active records.
- Preserve conflict registration results at the cap and through repeated overflow.

## [0.2.10] - 2026-12-31

### Fixed
- Keep attachment subject tags stable across native JSON formatting changes and read verified compact or pretty tags for the same subject without rewriting historical snapshots.
- Require legion-json 1.3.0, the first published release providing the native deterministic encoding APIs.

## [0.2.9] - 2026-12-31

### Fixed
- Report a replacement entrainment pairing as newly created when capacity eviction returns a new pairing ID.

## [0.2.8] - 2026-12-31

### Fixed
- Fully qualify sibling helper references in social runners and the shared spec setup so constant lookup remains explicit across nested components.
- Update the README to the current release version.
- Compile SQLite against the active ABI on Ruby 4.1 previews so the complete persistence suite runs without incompatible precompiled extensions.

## [0.2.7] - 2026-12-27

### Changed
- Test the same updated LLM and MCP companion revisions in CI and dependency audit. The LLM companion uses bounded PDF extraction without the pdf-reader dependency.

## [0.2.6] - 2026-12-26

### Fixed
- Keep caller context out of consent actor switch and tick hooks.
- Release rejected calibration receipts and refuse contradictory replay restores.
- Distinguish invalid attachment event IDs, validate scoped attachment policy reads and report actual pairing/group outcomes.
- Preserve engine-specific perspective rejection reasons in logs.

## [0.2.5] - 2026-12-24

### Added
- Let callers distinguish a direct usefulness judgment from a general acknowledgment during feedback classification. The optional block receives only the scope. The existing return values and input checks stay the same.

## [0.2.4] - 2026-12-22

### Added
- Configure Joint Attention, Mentalizing and Mirror System decay independently with positive whole seconds. Preserve existing intervals and keep Mirror resonance separate.
- Emit one native `log.unknown` marker immediately before each Conflict or Moral Reasoning chat call. Include the operation, prompt and system byte counts, and the relevant item count. Skipped calls emit no marker.
- Report social decisions, timer intervals, runner outcomes and elapsed milliseconds through Legion logging. Distinguish new feedback from replay, invalid evidence and incomplete inference.
- Accept a verified counterpart and an installation as distinct inputs. Rebuild each attachment from its relationship and project snapshot without updating shared runner state.
- Compare the latest confirmed contact against that scope's observed intervals. Missing, stale and insufficient evidence cannot establish an unusual gap.
- Ask whether to consult an already authorized reference for a supported open need, subject to the existing clarification controls. The answer cannot grant access.

### Fixed
- Disable scheduled consent tier evaluation by default. A timer requires `consent.evaluation_enabled` set to `true` at startup and at each tick. Explicit evaluation and approval rules stay unchanged.
- Ignore incomplete, filtered, failed and tool-bearing answers in conflict and moral reasoning. Keep the caller's decision, local stale notice and mechanical evaluation when inference cannot supply a completed assistant answer.
- Preserve the score for a claimed delivery when a human reply is retried after interruption. A bounded replay marker, weights and history travel in the same private snapshot. A conflicting or stale claim cannot change weights.
- Separate human choices, verified task checks and contact counts. A conversation alone cannot raise reliability or create a reciprocal exchange or a presumed intention. Retire the role-based `partner_signal` and `peer_signal` settings.

## [0.2.3] - 2026-12-22

### Fixed
- Preserve each council proposal’s quorum and deadline when settings change. Reject late votes before the scheduled sweep and keep same-category proposals separate in Apollo.
- Apply live settings to Mirror defaults, bond stages and style, reputation and belief updates. Discard ungraded predictions when their agent model is evicted.
- Restore reputation through the framework JSON decoder and skip malformed scores. Report an unknown consent domain without creating it, and expire approval requests at their original deadline.
- Load Social defaults in standalone and hosted use. Apply profile overrides and reloads consistently across nested runners and clients.
- Persist consent through the Social local model. Check installed extensions against the registered extension names and report scanner failures through the framework.
- Make scheduled governance scans callable through the normal runner. Standalone governance checks and Mirror simulations now have logging without a running host.
- Submit conflict resolution, stale conflict analysis, action evaluation and dilemma resolution once through the native chat helper. Read the completed response directly, preserve caller decisions and keep tools and debate disabled.
- Load both clients independently of the host. Report connection and provider failures through the native exception handler and let programming errors propagate.
- Keep a delivered, agent-bound calibration receipt available for explicit feedback after a neutral turn with timing information.
- Run scheduled resonance decay on the Resonance runner. Hosted Mirror runners share observations and simulations so the timer decays their state. Each standalone client retains its own engine.

### Dependencies
- Require `legion-data` 1.11.12 or later for connection-scoped SQLite models and the shared extension registry. Declare the matching Sequel dependency directly for the local model.
- Require `legion-llm` 0.16.62 or later for the native keyword chat helper and connection check.
- Require `legion-logging` 1.5.0 or later for native exception reporting in standalone and hosted use.
- Require `legion-settings` 1.4.5 or later for nested extension settings and partial defaults.

### Added
- Configure conflict age and scan intervals independently. Use current Social settings for new moral weights, sensitivities, dilemma severity, learning rates, history limits and advancement thresholds.
- Configure attachment signals, Mirror simulations and decay, Theory of Mind retention, social graph scoring, council policy and timer intervals in `extensions.agentic.social`. Retention stays within the original ceilings and council requirements cannot fall below three members and a 0.66 quorum.
- Restore validated calibration weights, baselines and history together under the owning store’s lock.
- Configure clarification timing and evidence, calibration and receipt limits, consent recommendations, trust, bond health and prediction scoring under `extensions.agentic.social`. Preserve existing defaults, fixed replay protection, pending approval deadlines and private snapshot formats.
- Evaluate optional clarification inside a current partner conversation using relevant uncertainty, verified owner scope, explicit opt-in and prior reactions. Respect withdrawal and suppress repeated or unwanted prompts. The evaluator never sends a message or grants an action.

### Changed
- Accept GAIA’s optional or required `identity:` keyword for scoped attachment settings. Continue withholding snapshots from positional-only hosts.
- Preserve signed reaction scoring and prior baselines for legacy advisories. Agent-bound and delivered receipts still require a matching advisory ID and explicit human feedback.
- Restore a single partner's trust through an explicitly scoped private snapshot. Deployment snapshots continue to exclude partner ratings.
- Restrict hosted bond reflection to verified agent and partner records. Skip unscoped history, reference-only Apollo and unsupported hosts. Redact storage failures and surface programming errors.
- Withhold scoped snapshots when an optional GAIA host lacks the 0.12.0 partner lookup or blocks the subject. Use private, digested tags for partner reputation and trust.
- Use explicit keyword arguments for trust, consent and advisory operations. Preserve the existing trust lookup name as an alias.
- Restore consent and peer snapshots through the framework JSON and data helpers. Keep partner identifiers out of trust tags and malformed snapshot contents out of logs.

## [0.2.2] - 2026-12-18
### Changed
- Classify short direct human feedback as positive, negative, correction or neutral. Exclude document, tool and replay input. Message length, response time and continued contact no longer earn credit.
- Calibration requires a matching advisory ID. Scope private receipts and snapshots by agent and human, accept delivered sources only, and consume each outcome once. Disable global partner synchronization, extraction and promotion. Tag attachment and Theory of Mind snapshots as private and use digests instead of names in subject tags.
- Theory of Mind returns a prediction ID and requires that ID and its original subject for explicit outcome reports. A new message records the channel used and leaves the prediction pending.
- Re-enable the consent and trust persistence suites with disposable SQLite. Keep deployment trust separate from partner-specific ratings in lookups, delegation, erasure and legacy snapshots.
- Preserve 0.2.1 consent safeguards. Reject expired approvals at approval time and invalidate pending approvals when their domain changes tier.

## [0.2.1] - 2026-12-16
### Fixed
- Correct calibration reaction scoring for mixed positive/negative wording and signed implicit continuation signals.
- Apply signed latency and message-length evidence around partner baselines, while leaving omitted and threshold signals neutral.

## [0.2.0] - 2026-10-29
### Changed
- Scope calibration by human and match pending feedback to existing exchange attribution. Identified feedback cannot consume legacy unattributed receipts; callers must pass matching identity and applied exchange context.
- Preserve partner identity in serialized trust state. Older readers that discard this identity are not safe rollback targets for scoped trust data.
### Fixed
- Reject ambiguous and duplicate feedback; evaluate against prior baselines and prioritize explicit corrections over weak timing/length cues.
- Stop treating delayed or terse replies as negative evidence, and leave missing measurements out of baseline updates.
- Honor partner-scoped trust during recording, reinforcement, lookup, and delegation queries.
- Reject expired consent approvals synchronously and invalidate pending approval after a tier change without affecting other domains.

## [0.1.21] - 2026-07-16
### Added
- `CalibrationStore#record_advisory` gains `applied:` kwarg to store which behavioral synapses were applied alongside the advisory.
- `CalibrationStore#evaluate_reaction` now returns `reaction_score` (Float 0.0–1.0) and `applied` hash in its result hash, enabling legion-gaia's H2 synapse grading path.
- `Calibration` runner `record_advisory_meta` accepts and passes through the `applied:` kwarg.
- `Calibration` runner `update_calibration` passes through `reaction_score` and `applied` from the store result.

## [0.1.20] - 2026-07-16
### Added
- `CalibrationRegistry`: per-identity `CalibrationStore` instances keyed by identity string, fixing the grading-contamination bug where one interlocutor's reactions moved another's calibration weights.
- `CalibrationRegistry#erase_partner!(identity:)`: removes all calibration data for a given identity, leaving others untouched.
- `CalibrationRegistry#known_identities`: returns all registered identity keys.
- `CalibrationRegistry#to_apollo_entries_for(identity:)`: returns Apollo persistence entries scoped to one identity.
- `TrustMap` gains `partner_identity:` keyword on `get`, `get_or_create`, and `record_interaction` — entries are keyed as `(partner_identity, agent_id, domain)` for H7 scoping.
- `TrustMap#erase_partner!(identity:)`: removes all trust entries scoped to the given partner identity and marks the map dirty.

## [0.1.19] - 2026-06-01
### Fixed
- Calibration LLM preference extraction now uses `Legion::LLM.chat` with explicit system/user messages instead of legacy `Legion::LLM.ask`.
- Governance Proposal store now persists to Apollo Local on create, vote, and resolution — safety-critical proposal state survives restarts.
- ConsentMap changes (tier changes, action outcomes, pending approvals) are now saved to local storage automatically on every mutation.
- ConflictLog now evicts old resolved conflicts (30-day retention) and enforces a 1000-entry cap to prevent unbounded memory growth.

## [0.1.18] - 2026-05-29
### Added
- Database index on `trust_entries.domain` column for faster filtered domain lookups

## [0.1.17] - 2026-05-15
### Fixed
- Social LLM enhancers now send explicit system and user messages to native `Legion::LLM.chat` dispatch instead of opening legacy nil-input chat sessions.
- Calibration LLM preference upsert now passes `access_scope: 'private'` and `identity_principal_id: nil` to prevent daemon process identity injection on personal data writes.

## [0.1.16] - 2026-05-07
### Fixed
- Calibration preference storage now handles symbol-keyed parsed LLM preferences without dropping domain or value.
- Consent restore preserves pending approval fields after local DB reloads.
- Shadow AI scans flag scan failures as issues, conflict stale checks parse restored string timestamps, and moral reasoning reinforcement uses dilemma severity.

## [0.1.15] - 2026-04-27
### Fixed
- Stop social calibration partner-knowledge promotion when Legion is shutting down or Apollo Local becomes unavailable between promotable tag groups

## [0.1.14] - 2026-04-22
### Added
- `Governance#review_transition` method — API expected by lex-extinction for containment governance gate
- Mirror::Actor::ResonanceDecay (120s) for `decay_resonances`
### Fixed
- `Governance#validate_action` now logs the action parameter instead of ignoring it
- Documented Mirror vs MirrorSystem state isolation and ObservedBehavior class distinctions

## [0.1.13] - 2026-04-15
### Changed
- Set `mcp_tools?`, `mcp_tools_deferred?`, and `transport_required?` to `false` — internal cognitive pipeline extension

## [0.1.12] - 2026-04-03
### Fixed
- fix TheoryOfMind phase key from social to social_cognition to match GAIA phase map

## [0.1.11] - 2026-04-03

### Fixed
- `retrieve_from_apollo_local` now correctly unpacks `{ success:, results: }` hash from `Apollo::Local.query_by_tags` instead of treating it as an array

## [0.1.10] - 2026-03-31

### Fixed
- `extract_style_signals`: replace hardcoded `frequency_variance: 0.0` and `reciprocity_imbalance: 0.0` with real computations (`compute_frequency_variance` from hourly bucket counts, `compute_reciprocity_imbalance` from agent/human direction ratio); `:anxious` attachment style is now reachable
- `reflect_on_bonds`: `narrative:` field now returns a mechanically generated sentence (stage, style, health, chapter, milestones) instead of always nil
- `reflect_on_bonds`: add `absence_exceeds_pattern:` field backed by `Legion::Extensions::Agentic::Memory::CommunicationPattern` when available, falling back to Apollo Local communication pattern data
- `retrieve_interaction_traces` in calibration: split into `retrieve_from_memory` + `retrieve_from_apollo_local` fallback; now returns data from Apollo Local when lex-agentic-memory is absent
- `check_airb_compliance` in shadow_ai: return `reason:` field alongside `source: :unavailable` so callers know why the check could not run; emit debug log entry

## [0.1.9] - 2026-03-31

### Added
- Calibration sub-module: CalibrationStore with EMA tracking, explicit feedback detection, partner baseline tracking
- CalibrationRunner: update_calibration, record_advisory_meta, detect_explicit_feedback, calibration_weights, calibration_stats
- sync_partner_knowledge: LLM preference extraction (weekly) + partner knowledge promotion to Apollo Global
- Apollo Local persistence via dirty?/to_apollo_entries/from_apollo pattern

## [0.1.8] - 2026-03-31

### Added
- Attachment sub-module for Phase C bond modeling
- `AttachmentModel`: per-agent attachment strength, style, and stage tracking with EMA updates and no-regression stage transitions
- `AttachmentStore`: in-memory store with dirty tracking and Apollo Local persistence (`to_apollo_entries`, `from_apollo`)
- `Attachment` runner: `update_attachment` (tick integration), `reflect_on_bonds` (dream cycle orchestrator reading cross-module bond data), `attachment_stats`

## [0.1.7] - 2026-03-31

### Changed
- Migrate `TrustMap` persistence from Data::Local SQLite to Apollo Local (`to_apollo_entries`, `from_apollo`)
- Add dirty tracking (`dirty?`, `mark_clean!`) to `TrustMap` matching SocialGraph/MentalStateTracker pattern
- Tag schema: `['trust', 'trust_entry', '<agent_id>', '<domain>']` with optional `'partner'` tag via BondRegistry
- Remove Data::Local migration registration from trust entry point (migration file retained for existing installs)
- Add one-time `scripts/migrate_trust_to_apollo.rb` for legacy SQLite data migration

## [0.1.6] - 2026-03-31

### Added
- `update_social` accepts `human_observations:` kwarg; processes each observation into reputation signals (partner: 0.8 confidence, others: 0.5) and records communication reciprocity
- `SocialGraph#reputation_changes` array tracks dimension-level changes per update cycle; cleared at start of each `update_social` call
- `update_social` return hash includes `:reputation_updates` key with agent-level summary
- `update_theory_of_mind` accepts `human_observations:` kwarg; builds communication and channel-preference beliefs, infers engagement intent from direct-address observations, validates pending predictions
- `MentalStateTracker#pending_prediction(agent_id:)` returns most recent unvalidated prediction log entry
- Dirty tracking (`dirty?`, `mark_clean!`) on `SocialGraph` and `MentalStateTracker`
- Apollo Local persistence (`to_apollo_entries`, `from_apollo`, `mark_clean!`) on `SocialGraph` and `MentalStateTracker`; partner agents tagged with `'partner'` when `Legion::Gaia::BondRegistry` is present

## [0.1.5] - 2026-03-30

### Changed
- update to rubocop-legion 0.1.7, resolve all offenses

## [0.1.4] - 2026-03-26

### Changed
- fix remote_invocable? to use class method for local dispatch

## [0.1.3] - 2026-03-23

### Changed
- route llm calls through pipeline when available, add caller identity for attribution

## [0.1.2] - 2026-03-22

### Changed
- Add legion-cache, legion-crypt, legion-data, legion-json, legion-logging, legion-settings, legion-transport as runtime dependencies
- Replace direct Legion::Logging calls with injected log helper in all runner modules
- Update spec_helper with real sub-gem helper stubs

## [0.1.1] - 2026-03-18

### Changed
- Enforce PRIORITY_TYPES validation in ShiftingEngine#add_perspective (returns error hash for invalid priorities)

## [0.1.0] - 2026-03-18

### Added
- Initial release as domain consolidation gem
- Consolidated source extensions into unified domain gem under `Legion::Extensions::Agentic::<Domain>`
- All sub-modules loaded from single entry point
- Full spec suite with zero failures
- RuboCop compliance across all files
