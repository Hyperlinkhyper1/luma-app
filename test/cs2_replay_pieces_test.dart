import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/cs2_dataset_repository.dart';

void main() {
  test('regroups a file stream into fixed-size upload pieces', () async {
    final data = Stream<List<int>>.fromIterable([
      [0, 1, 2],
      [3, 4, 5, 6, 7, 8, 9, 10],
      [11],
    ]);

    final pieces =
        await Cs2DatasetRepository.replayPieces(data, size: 4).toList();

    expect(pieces, [
      [0, 1, 2, 3],
      [4, 5, 6, 7],
      [8, 9, 10, 11],
    ]);
  });

  test('keeps a short tail as the last piece', () async {
    final pieces = await Cs2DatasetRepository.replayPieces(
      Stream.value(List.generate(10, (i) => i)),
      size: 4,
    ).toList();

    expect(pieces.map((piece) => piece.length), [4, 4, 2]);
  });
}
