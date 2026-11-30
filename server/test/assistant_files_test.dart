import 'package:luma_sync_server/assistant_files.dart';
import 'package:test/test.dart';

void main() {
  test('recognizes requests that carry the Office edit tool', () {
    expect(
      assistantRequestEditsOfficeFiles({
        'tools': [
          {
            'type': 'function',
            'function': {'name': 'edit_office_file'},
          },
        ],
      }),
      isTrue,
    );
    expect(
      assistantRequestEditsOfficeFiles({
        'tools': [
          {
            'type': 'function',
            'function': {'name': 'web_search'},
          },
        ],
      }),
      isFalse,
    );
    expect(assistantRequestEditsOfficeFiles({'messages': []}), isFalse);
  });
}
