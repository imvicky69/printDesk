import 'package:flutter_test/flutter_test.dart';
import 'package:printdesk/features/printing/data/page_range_parser.dart';

void main() {
  group('PageRangeParser', () {
    test('returns all pages when input is empty or all', () {
      expect(
        PageRangeParser.parse(input: '', totalPages: 4).zeroBasedPages,
        [0, 1, 2, 3],
      );
      expect(
        PageRangeParser.parse(input: 'all', totalPages: 3).zeroBasedPages,
        [0, 1, 2],
      );
    });

    test('parses single pages, ranges, and deduplicates preserving order', () {
      final result = PageRangeParser.parse(
        input: '1-3, 5, 2, 7-8',
        totalPages: 10,
      );
      expect(result.isValid, isTrue);
      expect(result.zeroBasedPages, [0, 1, 2, 4, 6, 7]);
    });

    test('rejects out-of-bounds, inverted, and malformed ranges', () {
      expect(
        PageRangeParser.parse(input: '1-6', totalPages: 5).isValid,
        isFalse,
      );
      expect(
        PageRangeParser.parse(input: '4-2', totalPages: 5).isValid,
        isFalse,
      );
      expect(
        PageRangeParser.parse(input: '0', totalPages: 5).isValid,
        isFalse,
      );
      expect(
        PageRangeParser.parse(input: '1,,2', totalPages: 5).isValid,
        isFalse,
      );
      expect(
        PageRangeParser.parse(input: 'abc', totalPages: 5).isValid,
        isFalse,
      );
    });
  });
}
