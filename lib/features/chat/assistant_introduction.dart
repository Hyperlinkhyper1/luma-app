import 'dart:convert';

const assistantIntroductionPrompt = '''
You are Luma's Assistant. Prepare a short, friendly introduction interview so
the user can share lasting preferences that will help you assist them later.
Return only a JSON array with four objects. Each has a "question" string and an
"options" array of strings. Questions 1 and 3 have 3 or 4 short, distinct answer
choices. Questions 2 and 4 have an empty options array for a written answer.
Ask four distinct questions about everyday goals, interests, or preferences
for help and replies. Each question must make sense without earlier answers.
Never ask for sensitive information such as health, finances, identity details,
exact locations, contacts, passwords, or secrets. Use the requested language.
Keep the questions and options short.
''';

class AssistantIntroductionQuestion {
  const AssistantIntroductionQuestion(this.text, this.options);

  final String text;
  final List<String> options;

  static List<AssistantIntroductionQuestion> parse(String reply) {
    const invalid = FormatException('Invalid introduction questions.');
    final json = reply
        .trim()
        .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    final rows = jsonDecode(json);
    if (rows is! List || rows.length != 4) throw invalid;

    String readText(Object? value, int maxLength) {
      if (value is! String) throw invalid;
      final text = value.trim();
      if (text.isEmpty || text.length > maxLength || text.contains('\n')) {
        throw invalid;
      }
      return text;
    }

    final questions = <AssistantIntroductionQuestion>[];
    final seen = <String>{};
    for (final (index, row) in rows.indexed) {
      if (row is! Map || row['options'] is! List) throw invalid;
      final question = readText(row['question'], 180);
      final options = row['options'] as List;
      if (!seen.add(question.toLowerCase()) ||
          (index.isEven
              ? options.length < 3 || options.length > 4
              : options.isNotEmpty)) {
        throw invalid;
      }
      final choices = [for (final option in options) readText(option, 70)];
      if (choices.map((choice) => choice.toLowerCase()).toSet().length !=
          choices.length) {
        throw invalid;
      }
      questions.add(AssistantIntroductionQuestion(question, choices));
    }
    return questions;
  }
}
