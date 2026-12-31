# lex-agentic-social

Version 0.2.11 brings social cognition, governance and multi-agent interaction together under `Legion::Extensions::Agentic::Social`.

## Sub-Modules

| Sub-Module | Purpose |
|---|---|
| `Legion::Extensions::Agentic::Social::Calibration` | Match human feedback to delivered adjustments |
| `Legion::Extensions::Agentic::Social::Attachment` | Track relationship state |
| `Legion::Extensions::Agentic::Social::Initiative` | Check whether a clarification is eligible |
| `Legion::Extensions::Agentic::Social::Social` | Group membership, multi-dimensional reputation, reciprocity, norm violations |
| `Legion::Extensions::Agentic::Social::TheoryOfMind` | BDI model — belief/desire/intention tracking, false-belief detection |
| `Legion::Extensions::Agentic::Social::Mentalizing` | Mentalizing network — tracking of mentalizing capacity |
| `Legion::Extensions::Agentic::Social::SocialLearning` | Learning by observation — vicarious reinforcement |
| `Legion::Extensions::Agentic::Social::PerspectiveShifting` | Deliberate perspective adoption |
| `Legion::Extensions::Agentic::Social::Trust` | Domain-scoped trust scores — asymmetric reinforcement and decay |
| `Legion::Extensions::Agentic::Social::Conflict` | Conflict registration, severity-based posture, optional LLM resolution |
| `Legion::Extensions::Agentic::Social::Conscience` | Internalized moral compass — guilt/pride signal generation |
| `Legion::Extensions::Agentic::Social::Consent` | Four-tier consent gradient with earned autonomy, HITL gate |
| `Legion::Extensions::Agentic::Social::MoralReasoning` | Six Haidt foundations, six Kohlberg stages, six ethical frameworks |
| `Legion::Extensions::Agentic::Social::Governance` | Four-layer governance — council proposals, quorum voting, action validation |
| `Legion::Extensions::Agentic::Social::JointAttention` | Shared attention between agents — coordinating focus |
| `Legion::Extensions::Agentic::Social::Mirror` | Mirror neuron analog — action observation, simulation, and resonance decay |
| `Legion::Extensions::Agentic::Social::MirrorSystem` | Extended mirror system with resonance-based familiarity tracking |
| `Legion::Extensions::Agentic::Social::Entrainment` | Rhythmic synchronization between agents |
| `Legion::Extensions::Agentic::Social::Symbiosis` | Mutually beneficial cognitive partnerships |
| `Legion::Extensions::Agentic::Social::Apprenticeship` | Expert-novice learning relationships |

## Learning from a partner

Use `Legion::Extensions::Agentic::Social::Calibration.feedback` on a single verified human turn. It is a deterministic classifier. The caller owns authentication, conversation history reconciliation, and approval to learn. Pass source and content types through from the original frame. A classification alone cannot establish which action was useful.

An optional block receives `:usefulness` once for a direct helpful or unhelpful judgment. General praise, thanks, negative reports about correctness and corrections do not yield that scope. The method still returns its original classification. The application must verify the delivered answer and identify what the person is rating.

```ruby
require 'legion/extensions/agentic/social/calibration'

Legion::Extensions::Agentic::Social::Calibration.feedback(content: 'No failures, thanks.')                  # :neutral
Legion::Extensions::Agentic::Social::Calibration.feedback(content: 'Wrong answer.')                         # :negative
Legion::Extensions::Agentic::Social::Calibration.feedback(content: 'No, lead with the rollback test.')      # :correction
Legion::Extensions::Agentic::Social::Calibration.feedback(content: 'That was helpful.')                     # :positive
Legion::Extensions::Agentic::Social::Calibration.feedback(content: 'Perfect!', source_type: :tool)           # :neutral
```

Use the trusted `agent_id:` and `identity:` together for multi-instance calibration. Supply the actual delivered source IDs, then report the matching conversation, exchange and advisory. A correction can reduce support for a delivered adjustment. Only the partner model may decide whether the replacement applies beyond this conversation.

```ruby
runner = Legion::Extensions::Agentic::Social::Calibration::Client.new
reply = { advisory_id: 'advice-1', conversation_id: 'conversation-1', exchange_id: 'turn-1' }
receipt = reply.merge(delivery_status: :returned, adjustment_ids: ['format-1'])
runner.record_advisory_meta(
  agent_id: 'agent-a', identity: 'principal-a', advisory_id: reply[:advisory_id],
  advisory_types: [:format_adjustment], applied: receipt
)
runner.update_calibration(agent_id: 'agent-a', identity: 'principal-a', observation: reply.merge(content: 'That was helpful.'))
runner.calibration_weights(agent_id: 'agent-a', identity: 'principal-a')
```

Unmatched, ambiguous or nonhuman replies cannot change weights. Calibration retains a bounded, process-local receipt index. The GAIA response journal owns cross-process deduplication and delivery. The legacy partner sync, LLM extraction and global promotion methods return `:skipped` with `:private_partner_data` and never send relationship history elsewhere.

For Theory of Mind, retain the `prediction_id` from `predict_behavior` and pass it with the original `agent_id` to `record_outcome`. Only an explicit observed outcome updates a pending prediction with an action. Incoming conversation leaves pending predictions unchanged.

Use `partner_identity:` on trust updates and lookups for a specific partner. Private ratings stay in that partner's trust map and are excluded from deployment snapshots. Existing deployment-wide consent and peer trust cannot supply a private calibration outcome.

For agent-bound receipts, the stored latency and message-length baselines are descriptive. Timing alone leaves a receipt pending so an explicit positive response or correction can still be matched to it.

### Scoped attachment

The host constructs a `Legion::Extensions::Agentic::Social::Attachment::Subject` from a verified identity, its installation and an opaque scope bound to that relationship generation and project. For each accepted contact the host calls `update_attachment` with the subject, previous snapshot and accepted event digest. It commits the returned snapshot and replay marker in the same transaction. The snapshot contains only digests, counters and model values. A failed transaction leaves no changes in a shared runner.

Pass that same scoped snapshot to `reflect_on_bonds` after restart. The attachment model distinguishes the observed counterpart from the installation. Its strength and stage convey no permissions. An optional authorized contact pattern can support an elapsed-gap estimate only when its most recent event matches and enough positive intervals are present. A missing tick supplies no evidence. The host owns quiet periods, candidate persistence and any independent decision about outreach.

New attachment subject tags use deterministic native JSON encoding. Readers also verify the historical pretty encoding of the same installation, person and scope. Reads leave historical snapshots untouched; an ordinary accepted contact writes the deterministic tag. An unrecognized subject is rejected without resetting its state.

### Human choices and verified checks

The host supplies a short-lived `Legion::Extensions::Agentic::Social::TaskEvidence` from one authorized relationship, project and accepted turn. Social counts human choices and verified technical checks separately. It filters the task before applying the evidence window and rejects conflicting duplicates. It never infers human reliability, reciprocity or engagement intentions from a message, its length or a partner label. The old `partner_signal` and `peer_signal` settings no longer affect scores. Explicit peer reputation and exchange operations remain available.

### Optional clarification

`Legion::Extensions::Agentic::Social::Initiative.evaluate` evaluates one relevant Memory hypothesis for the current answer. The caller supplies a verified `agent_id`, the relationship digest as `identity`, the `hypothesis`, an explicit boolean `enabled`, the epoch time `now` and the already scoped `history`. The result contains only `eligible`, `reason` and an optional `retry_at` deadline. The ordinary answer provider owns any wording in the person's language.

The `reference_choice` reason distinguishes a supported human need or opportunity from the unresolved question of consulting a permitted reference. It requires evidence IDs and explicit support. It observes the same consent, relevance and cooldown rules. Only the reference owner can grant access.

Record delivered exposures as `asked`, with a hashed concept `id`, hashed topic `domain` and epoch `at`. By default, space questions one day apart across the relationship and one week apart per topic. A dismissal or correction suppresses the topic for 30 days. A decline or unwanted suggestion blocks the topic. Withdrawal blocks the relationship until explicitly re-enabled. GAIA owns persistence, consent and the history bound. Missing, malformed or excessive history suppresses clarification. The policy cannot send a message or authorize an action.

## Deployment settings

Use `extensions.agentic.social` in Legion settings. Hosted and standalone callers share the [same defaults](lib/legion/extensions/agentic/social/settings.rb). Only the keys you provide change. This example spaces repeated questions about a topic ten days apart, allows fifteen minutes to grade a delivered adjustment, and shortens the Mirror simulation history. It also raises the council minimum to five.

```json
{
  "extensions": {
    "agentic": {
      "social": {
        "initiative": { "cooldown_days": { "asked": 10 } },
        "calibration": { "advisory_ttl_seconds": 900 },
        "mirror": { "max_simulations": 40, "history_limit": 10 },
        "governance": { "min_council_size": 5 }
      }
    }
  }
}
```

The extension validates each section on use. The consent timer stays off unless its switch is the literal boolean `true`. Other invalid types, nonfinite values and inconsistent thresholds raise `ArgumentError`. Use positive integers for counts and durations, booleans for switches, and fractions from 0 to 1 for scores, rates and weights. A zero rate disables the corresponding adjustment. Each set of strength, health or reputation weights must sum to one. Lowering a retention limit trims the affected collection on its next update.

| Section | Available settings and limits |
|---|---|
| `initiative` | `min_relevance`, `min_confidence`, `settled_confidence`, `min_evidence` (1–6), `confirm_single_inference`, `confirm_conflicts`, and `cooldown_days` for `unrelated`, `asked`, `dismissed` and `corrected`. The minimum confidence must be below the settled threshold. The two switches let an otherwise eligible hypothesis exceed that ceiling. |
| `calibration` | `feedback_strength` (positive), `delivered_confidence`, `learning_rate`, `suppression_threshold`, `max_feedback_bytes` (up to 512) and `ignored_phrases` (an array of short literal replies to exclude from explicit grading). `max_advisories`, `advisory_ttl_seconds` and `history_limit` can be reduced from 256, 3600 and 50. |
| `calibration` for older clients | `baseline_rate`, `min_confidence`, positive `length_ratio`, `fast_latency_ratio` between zero and one, `slow_latency_ratio` above one, and `legacy_weights` for `response_latency`, `message_length`, `direct_address` and `continuation`. These do not provide evidence on agent-bound deliveries. |
| `conflict` | `stale_timeout_seconds` (86400) defines when an active conflict is stale. `stale_check_interval_seconds` (3600) schedules the check. Both must be positive integers. |
| `moral_reasoning` | New principles and foundations use `default_weight` (0.5, minimum 0.1). New foundations use `default_sensitivity` (0.5) and dilemmas use `default_severity` (0.5). Explicit inputs take precedence. |
| `moral_reasoning` updates | `reinforcement_rate` (0.1), `decay_rate` (0.01) and `unchosen_impact` (0.5) apply on the next update. `min_development_resolutions` (3), `min_advancement_resolutions` (5) and `advancement_severity` (0.4) govern stage changes. |
| `moral_reasoning` limits | `max_dilemmas` (100), `max_principles` (50) and `history_limit` (300) may be reduced. New additions respect lower limits and the history is trimmed on its next write. |
| `consent` | `evaluation_enabled` defaults to `false`. Set `evaluation_interval_seconds`, `min_actions`, `cooldown_seconds`, `promotion_threshold` above `demotion_threshold`, `approval_timeout_seconds` up to 259200 and `history_limit` up to 50. Changing recommendations cannot grant autonomous access. |
| `trust` | `initial_trust`, `consider_threshold`, `delegate_threshold`, `reinforcement`, `penalty`, `decay_rate` and `decay_interval_seconds`. The delegation threshold must exceed both initial trust and the consideration threshold. |
| `attachment` | `strength_weights`, `strength_alpha`, `frequency_saturation`, `variance_min_observations`, `variance_bucket_seconds`, `stage_thresholds`, `style_thresholds`, `base_separation_tolerance` and `separation_tolerance_growth`. Separation counts can be zero. Reflection uses a positive `absence_gap_multiplier` and `health_weights` for strength, reciprocity and consistency. |
| `mirror` | `max_events` up to 500, `max_simulations` and `history_limit` up to 300, `simulation_confidence`, `default_resonance`, `resonance_boost`, `resonance_decay` and `decay_interval_seconds`. The four ordered `label_upper_bounds` define the same five bands for resonance, empathy and confidence. |
| `joint_attention`, `mentalizing`, `mirror_system` | Set `decay_interval_seconds` independently in each section. Defaults are 120, 300 and 120 seconds, respectively. The `mirror` resonance timer retains its own setting. |
| `theory_of_mind` | `prediction_alpha`, `observation_confidence`, `default_belief_confidence`, `belief_decay_rate`, `confidence_threshold`, `uncertainty_threshold`, `critical_desires_for_stress`, `intention_confidence_levels` and `desire_priorities`. Set `prediction_history` up to 200, `max_agent_models` up to 100, `max_beliefs_per_agent` up to 50, `max_desires_per_agent` up to 20, and `max_intentions_per_agent` and `recent_actions_limit` up to 10. |
| `social_graph` | `max_groups` up to 20, `reciprocity_window` up to 50, `initial_reputation`, `initial_cohesion`, `reputation_alpha`, `reputation_weights`, `violation_penalty`, `mesh_peer_weight`, `standing_thresholds` and `cohesion_thresholds`. |
| `governance` | `min_council_size` at least 3, `quorum_fraction` from 0.66 to 1, `vote_timeout_seconds` up to 86400, `proposal_load_limit` up to 1000, `vote_sweep_interval_seconds` and `scan_interval_seconds`. |

Explicit positive and negative feedback score `(1 ± feedback_strength) / 2`, giving 0.675 and 0.325 by default. Neutral is always 0.5. GAIA applies its own reaction thresholds, so a small strength can fall inside its neutral range. Suppression applies strictly below `suppression_threshold`.

Receipt and approval deadlines are set when each request arrives. Changing settings cannot extend them. A shorter grading period keeps replay protection for the original hour. Existing trust snapshots retain their original interpretation. The settings cannot override opt-in, refusals, withdrawal, owner checks, private tags or delivery requirements.

## Conflict and moral reasoning

The standalone clients remain usable while inference is stopped. Conflict records the caller's outcome and any supplied notes. Moral reasoning scores the affected foundations and uses the caller's choice and reasoning to resolve a valid dilemma.

Conflict storage retains its 1,000-entry cap by removing the oldest resolved records before the oldest active records. Resolved records older than 30 days expire first; a record exactly at that retention boundary remains eligible for ordinary capacity retention.

When inference is running, each eligible operation sends one `llm_chat` request with separate system instructions, a user prompt and the Social caller mode. Tools and debate are disabled. The helper accepts assistant text only when the response has no tools and ends with `end_turn` or `stop_sequence`. A truncated, filtered or failed answer leaves the local evaluation and caller's reasoning intact. Supplying resolution notes skips the conflict call. An unknown, resolved or invalid dilemma also skips inference.

A connection or provider failure is reported through `handle_exception` and leaves the ordinary local behavior available. Programming errors propagate. An advisory choice cannot change the caller's selected option. If the model favors a different option, the caller's reasoning stays with their choice.

```ruby
require 'legion/extensions/agentic/social/conflict/client'
require 'legion/extensions/agentic/social/moral_reasoning/client'

conflicts = Legion::Extensions::Agentic::Social::Conflict::Client.new
item = conflicts.register_conflict(parties: %w[agent partner], severity: :low, description: 'Choose a review time')
conflicts.resolve_conflict(conflict_id: item[:conflict_id], outcome: :resolved, resolution_notes: 'Review tomorrow')

ethics = Legion::Extensions::Agentic::Social::MoralReasoning::Client.new
ethics.evaluate_moral_action(action: :share_credit, affected_foundations: %i[care fairness])
```

## Actors

The gem defines nine periodic actors. The intervals below are defaults. Timers read the configured interval when scheduled. The governance scan reads registered extension names from the shared Data model. It reports worker approval checks as unavailable if the database has no approval status column. Provider checks read the enabled adapters from the LLM registry.

- `Legion::Extensions::Agentic::Social::Conflict::Actor::StaleCheck` — every 3600s, checks for stale conflicts
- `Legion::Extensions::Agentic::Social::Consent::Actor::TierEvaluation` is off by default. Set `extensions.agentic.social.consent.evaluation_enabled` to the boolean `true` before actor startup to schedule it. The first evaluation waits for `evaluation_interval_seconds` (3600 by default). Switching it off blocks subsequent ticks. Manual `evaluate_and_apply_tiers` calls remain available. Evaluation can apply promotions and demotions, request approval for autonomous access and expire pending approvals. Autonomous access still requires approval.
- `Legion::Extensions::Agentic::Social::Governance::Actor::ShadowAiScan` — every 86,400s, scans for shadow AI activity
- `Legion::Extensions::Agentic::Social::Governance::Actor::VoteTimeout` — every 300s, times out expired proposals
- `Legion::Extensions::Agentic::Social::JointAttention::Actor::Decay` — every 120s, decays joint attention focus
- `Legion::Extensions::Agentic::Social::Mentalizing::Actor::Decay` — every 300s, decays mentalizing model confidence
- `Legion::Extensions::Agentic::Social::Mirror::Actor::ResonanceDecay` — every 120s, reduces resonance in the engine shared by the hosted Observe, Simulate and Resonance runners. Each standalone `Mirror::Client` has its own engine and can call `decay_resonances` directly.
- `Legion::Extensions::Agentic::Social::MirrorSystem::Actor::Decay` — every 120s, decays mirror system activation
- `Legion::Extensions::Agentic::Social::Trust::Actor::Decay` — every 300s, decays all trust scores

## Safety Notes

`Legion::Extensions::Agentic::Social::Consent` governs whether actions require human approval — the HITL gate must not be bypassed. `Legion::Extensions::Agentic::Social::Governance` provides the council approval mechanism used by the extinction protocol for containment escalation.

## Compatibility and persistence

Each proposal records its required vote count and voting window when created. Later settings can tighten either rule. Votes arriving at or after the deadline time out even before the scheduled sweep. The optional Apollo local store uses a stable private key per proposal, so two decisions in the same category stay separate. Human deliberation still requires explicit human approval.

For GAIA, always pass both `agent_id:` and `identity:` directly. Delivery receipts require a matching advisory ID, conversation and exchange when present, and at least one applied source. Timing, message length and continued contact cannot move these weights.

Older clients without an agent or delivery envelope can continue reporting a single matching pending advisory. An identity and exchange in the original receipt must match the observation. With multiple possible matches, supply the advisory ID. Only this compatibility path uses signed continuation, timing and message length signals against the previous baseline. Explicit corrections take priority over these signals.

Use `Legion::Extensions::Agentic::Social::Calibration::Client.new(calibration_registry: registry)` to share an explicitly owned registry across clients. The registry separates agents and partners. Deduplication lasts one hour in memory. GAIA owns the durable journal.

After the host has verified a delivery and claimed a human response, its in-process client can call `apply_claimed_feedback` with a stable receipt digest, increasing sequence, the delivered adjustments and one classification. The snapshot stores bounded replay markers with the score and weight history, without retaining message text. An identical retry returns the original score. Conflicting receipts and older unrecognized sequences are rejected. The method is not a runner operation.

GAIA can pass a decoded, owner-scoped weight snapshot and its matching history to `Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore#restore!(snapshot:, history:)`. The store validates both before applying either. A rejected or erased snapshot returns `false`.

Pass the same verified `partner_identity:` to the trust map's `to_apollo_entries` and `from_apollo` methods to round-trip a single owner's private records through a private store. Owner and peer tags use digests. A deployment read ignores scoped rows, including old rows with raw partner identifiers. Trust and calibration cannot authorize an action or grant consent.

## Installation

Social requires Ruby 3.4 or later, `legion-json` 1.3.0 or later, `legion-data` 1.11.12 or later and `legion-llm` 0.16.62 or later. Consent registers its local migration at load time and works in memory when local data is disconnected. When connected, it stores domain state in `Legion::Data::Model::Local::Social::ConsentDomain`.

```ruby
gem 'lex-agentic-social'
```

## Runtime logs

The extension uses Legion’s logger and the current request or task context.
Look for `action=gaia_llm_call source=lex-agentic-social` at the native
`unknown` level (purple when color is enabled). Each marker precedes one
chat attempt and reports the operation, user prompt bytes (`input_bytes`),
system instruction bytes and number of exchanges, foundations or options.
It omits the text itself. A skipped call emits no marker.

Debug events show timer intervals and decision inputs such as evidence counts.
Info events include the runner action, outcome and monotonic `duration_ms`.
The calibration client reports whether a claim was accepted and whether it
replayed an existing result. A replay adds no second weight change.

Warnings identify rejected scope, malformed evidence, failed lookups and
incomplete model responses. A disabled consent timer and an ordinary
clarification cooldown are expected decisions.

## Development

The Gemfile uses sibling checkouts of Data, LLM, MCP and the LLM extension when present. Pull request checks use the same pinned LLM revision for CI and security while the keyword chat helper awaits publication. Other installations resolve the gemspec dependencies from RubyGems. Ruby 4.1 preview development installs compile SQLite against the active preview ABI.

```bash
bundle install
mkdir -p tmp
bundle exec rspec --format json --out tmp/rspec_results.json --format progress --out tmp/rspec_progress.txt
bundle exec rubocop
```

## License

MIT
