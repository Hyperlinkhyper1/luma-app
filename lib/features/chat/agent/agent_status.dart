import '../../../l10n/app_localizations.dart';
import '../live/live_moon.dart';
import '../widgets/chat_activity_timeline.dart';
import 'assistant_agent.dart';

/// One line on what the agent is doing, for the island and the Assistant
/// tab.
String agentStatusLine(AssistantAgent agent, L t) {
  if (!agent.running) return t.agentOff;
  switch (agent.mood) {
    case LiveMood.listening:
      return t.liveListening;
    case LiveMood.thinking:
      final tool = agent.runningTool;
      return tool == null
          ? t.assistantActivityThinking
          : chatToolLabel(tool, t);
    case LiveMood.speaking:
    case LiveMood.idle:
      break;
  }
  if (!agent.watching) return agent.problem ?? t.agentOn;
  return switch (agent.pause) {
    AgentPause.snoozed => t.agentSnoozed,
    AgentPause.dailyLimit => t.agentDailyLimitReached,
    AgentPause.problem => agent.problem!,
    AgentPause.hiddenWindow => t.agentLookingAway,
    AgentPause.none => switch (agent.lookedAt) {
      final app? => t.agentWatchingApp(app),
      null => t.agentWatching,
    },
  };
}
