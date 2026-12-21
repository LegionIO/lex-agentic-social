# lex-agentic-social

Version 0.2.3 brings social cognition, governance and multi-agent interaction together under `Legion::Extensions::Agentic::Social`.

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

Use `partner_identity:` on trust updates and lookups for a specific partner. The default deployment snapshot excludes these ratings. Existing deployment-wide consent and peer trust cannot supply a private calibration outcome.

### Optional clarification

`Legion::Extensions::Agentic::Social::Initiative.evaluate` evaluates one relevant Memory hypothesis for the current answer. The caller supplies a verified `agent_id`, the relationship digest as `identity`, the `hypothesis`, an explicit boolean `enabled`, the epoch time `now` and the already scoped `history`. The result contains only `eligible`, `reason` and an optional `retry_at` deadline. The ordinary answer provider owns any wording in the person's language.

Record delivered exposures as `asked`, with a hashed concept `id`, hashed topic `domain` and epoch `at`. By default, space questions one day apart across the relationship and one week apart per topic. A dismissal or correction suppresses the topic for 30 days. A decline or unwanted suggestion blocks the topic. Withdrawal blocks the relationship until explicitly re-enabled. GAIA owns persistence, consent and the history bound. Missing, malformed or excessive history suppresses clarification. The policy cannot send a message or authorize an action.

## Deployment settings

Use `extensions.agentic.social` in Legion settings. Hosted and standalone callers share the [same defaults](lib/legion/extensions/agentic/social/settings.rb). Only the keys you provide change. For example, this configuration spaces repeated questions about a topic ten days apart and lowers the time available to grade a delivered adjustment to fifteen minutes.

```json
{
  "extensions": {
    "agentic": {
      "social": {
        "initiative": { "cooldown_days": { "asked": 10 } },
        "calibration": { "advisory_ttl_seconds": 900 }
      }
    }
  }
}
```

The extension validates each section on use. Invalid types, nonfinite values and inconsistent thresholds raise `ArgumentError`. Use positive integers for counts and durations, booleans for switches, and fractions from 0 to 1 for scores, rates and weights.

| Section | Available settings and limits |
|---|---|
| `initiative` | `min_relevance`, `min_confidence`, `settled_confidence`, `min_evidence` (1–6), `confirm_single_inference`, `confirm_conflicts`, and `cooldown_days` for `unrelated`, `asked`, `dismissed` and `corrected`. The minimum confidence must be below the settled threshold. The two switches let an otherwise eligible hypothesis exceed that ceiling. |
| `calibration` | `feedback_strength` (positive), `delivered_confidence`, `learning_rate`, `suppression_threshold`, `max_feedback_bytes` (up to 512) and `ignored_phrases` (an array of short literal replies to exclude from explicit grading). `max_advisories`, `advisory_ttl_seconds` and `history_limit` can be reduced from 256, 3600 and 50. |
| `calibration` for older clients | `baseline_rate`, `min_confidence`, positive `length_ratio`, `fast_latency_ratio` between zero and one, `slow_latency_ratio` above one, and `legacy_weights` for `response_latency`, `message_length`, `direct_address` and `continuation`. These do not provide evidence on agent-bound deliveries. |
| `consent` | `min_actions`, `cooldown_seconds`, `promotion_threshold` above `demotion_threshold`, `approval_timeout_seconds` up to 259200 and `history_limit` up to 50. Changing recommendations cannot grant autonomous access. |
| `trust` | `initial_trust`, `consider_threshold`, `delegate_threshold`, `reinforcement`, `penalty` and `decay_rate`. The delegation threshold must exceed both initial trust and the consideration threshold. |
| `attachment` | A positive `absence_gap_multiplier` and `health_weights` for `strength`, `reciprocity` and `consistency` summing to one. |
| `theory_of_mind` | `prediction_alpha`, `observation_confidence` and `prediction_history` up to 200. |

Explicit positive and negative feedback score `(1 ± feedback_strength) / 2`, giving 0.675 and 0.325 by default. Neutral is always 0.5. GAIA applies its own reaction thresholds, so a small strength can fall inside its neutral range. Suppression applies strictly below `suppression_threshold`.

Receipt and approval deadlines are set when each request arrives. Changing settings cannot extend them. A shorter grading period keeps replay protection for the original hour. Existing trust snapshots retain their original interpretation. The settings cannot override opt-in, refusals, withdrawal, owner checks, private tags or delivery requirements.

## Actors

The gem defines nine periodic actors. The governance scan reads registered extension names from the shared Data model. It reports worker approval checks as unavailable if the database has no approval status column. Provider checks consult the enabled adapters registered by the optional LLM host.

- `Legion::Extensions::Agentic::Social::Conflict::Actor::StaleCheck` — every 3600s, checks for stale conflicts
- `Legion::Extensions::Agentic::Social::Consent::Actor::TierEvaluation` — every 3600s, evaluates and applies consent tiers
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

For GAIA, always pass both `agent_id:` and `identity:` directly. Delivery receipts require a matching advisory ID, conversation and exchange when present, and at least one applied source. Timing, message length and continued contact cannot move these weights.

Older clients without an agent or delivery envelope can continue reporting a single matching pending advisory. An identity and exchange in the original receipt must match the observation. With multiple possible matches, supply the advisory ID. Only this compatibility path uses signed continuation, timing and message length signals against the previous baseline. Explicit corrections take priority over these signals.

Use `Legion::Extensions::Agentic::Social::Calibration::Client.new(calibration_registry: registry)` to share an explicitly owned registry across clients. The registry separates agents and partners. Deduplication lasts one hour in memory. GAIA owns the durable journal.

GAIA can pass a decoded, owner-scoped weight snapshot and its matching history to `Legion::Extensions::Agentic::Social::Calibration::Helpers::CalibrationStore#restore!(snapshot:, history:)`. The store validates both before applying either. A rejected or erased snapshot returns `false`.

Pass the same verified `partner_identity:` to the trust map's `to_apollo_entries` and `from_apollo` methods to round-trip a single owner's private records through a private store. Owner and peer tags use digests. A deployment read ignores scoped rows, including old rows with raw partner identifiers. Trust and calibration cannot authorize an action or grant consent.

## Installation

Social requires Ruby 3.4 or later and `legion-data` 1.11.12 or later. Consent registers its local migration at load time and works in memory when local data is disconnected. When connected, it stores domain state in `Legion::Data::Model::Local::Social::ConsentDomain`.

```ruby
gem 'lex-agentic-social'
```

## Development

```bash
bundle install
mkdir -p tmp
bundle exec rspec --format json --out tmp/rspec_results.json --format progress --out tmp/rspec_progress.txt
bundle exec rubocop
```

## License

MIT
