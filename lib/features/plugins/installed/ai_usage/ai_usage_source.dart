/// Which local coding CLI a stored [AiUsageTurn] came from — determines
/// which provider's pricing table applies.
///
/// [antigravity] is a different kind of source from the others: Google
/// Antigravity's local logs don't record token counts at all, only message
/// text. Its turns carry an *estimated* token count derived from message
/// length (~4 chars/token), never an exact metered count. Cost is priced
/// only when the detected model matches a known Gemini or Claude family
/// (see `ai_usage_pricing.dart`'s `_antigravityPricingFor`) and is always
/// shown more tentatively than Claude Code/Codex's exact figures — see
/// `antigravity_scanner.dart` and `_displayName`/the `~` cost prefix in
/// `ai_usage_page.dart` for how this is surfaced distinctly in the UI.
///
/// [opencode] is unique in that a single turn can go through *any*
/// configured provider, not just one fixed to the tool itself. Its scanner
/// stores the turn's model as `"<providerID>/<modelID>"` (e.g.
/// `"anthropic/claude-opus-4-6"`) so pricing/display can route per-turn by
/// provider — see `opencode_scanner.dart`.
///
/// [freebuff] is a multi-harness orchestrator: a thread either runs through
/// an embedded copy of Claude Code/Codex CLI (in which case its model is
/// their own bare slug, e.g. `"claude-opus-4-8"`) or through Freebuff's own
/// native multi-provider catalog (in which case it's `"<providerID>/<id>"`
/// the same way opencode's is, e.g. `"z-ai/glm-5.3-flash"`) — see
/// `freebuff_scanner.dart`.
///
/// [luma] is luma's own AI — the Assistant chat and the one-off calls other
/// features make through the same providers (Mind Map suggestions, the
/// Minecraft crash analyzer). Nothing scans for these: each call is written
/// here the moment it finishes, from the token counts the provider returned
/// (see `AiUsageRepository.recordLumaCall`). Its model is stored as
/// `"<providerId>/<model>"` like opencode's — the provider being luma's
/// `AiProviderId` (`anthropic`/`openai`/`mistral`/`google`) — since the
/// chat can switch provider between messages.
/// [openRouter] groups routed turns on the dashboard. Stored turns retain
/// their original source for scanning, sync and session tracking.
enum AiUsageSource {
  claudeCode,
  codexCli,
  antigravity,
  opencode,
  freebuff,
  luma,
  openRouter,
}

/// Splits an opencode turn's stored `"<providerID>/<modelID>"` model into
/// its two halves, or null when it carries no provider prefix (a turn whose
/// record had no `providerID`). The single place that format is taken apart
/// — pricing, display names and the per-provider breakdown all route
/// through it so they can never disagree about where the boundary is.
(String provider, String modelId)? splitOpencodeModel(String model) {
  final slash = model.indexOf('/');
  if (slash < 0) return null;
  return (model.substring(0, slash), model.substring(slash + 1));
}

/// Reasoning-effort tier a turn was run at — the same tiers Claude Code
/// itself uses. Claude Code is the only source that records one, so turns
/// from the other sources store null.
///
/// A closed set, stored via `textEnum` like [AiUsageSource] rather than as a
/// free string, so the UI's switch over it is exhaustive and no display code
/// has to defend against blanks or unknown spellings. `effortFromLog`
/// is the single place a raw log value is turned into one of these.
enum AiEffort { minimal, low, medium, high, xhigh, max }

/// Parses the raw `effort` field of a Claude Code JSONL record. Returns null
/// for absent, blank, or unrecognised values — all of which display as
/// "Unspecified" rather than inventing a tier.
AiEffort? effortFromLog(String? raw) {
  if (raw == null) return null;
  final normalized = raw.trim().toLowerCase();
  for (final effort in AiEffort.values) {
    if (effort.name == normalized) return effort;
  }
  return null;
}
