/// Result of parsing a user-entered page range specification.
class PageRangeResult {
  const PageRangeResult.valid(this.zeroBasedPages) : errorMessage = null;
  const PageRangeResult.invalid(this.errorMessage)
    : zeroBasedPages = const [];

  final List<int> zeroBasedPages;
  final String? errorMessage;

  bool get isValid => errorMessage == null;
}

/// Parses and validates page range expressions such as `1-3, 5, 8-10`.
abstract final class PageRangeParser {
  static PageRangeResult parse({
    required String input,
    required int totalPages,
  }) {
    if (totalPages <= 0) {
      return const PageRangeResult.invalid('Document has no printable pages.');
    }

    final trimmed = input.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'all') {
      return PageRangeResult.valid(
        List<int>.generate(totalPages, (index) => index, growable: false),
      );
    }

    final segments = trimmed.split(',');
    final result = <int>[];
    final seen = <int>{};

    for (final rawSegment in segments) {
      final segment = rawSegment.trim();
      if (segment.isEmpty) {
        return const PageRangeResult.invalid(
          'Remove extra commas in page range (e.g. 1-3, 5).',
        );
      }

      if (segment.contains('-')) {
        final parts = segment.split('-');
        if (parts.length != 2) {
          return PageRangeResult.invalid('Invalid range "$segment".');
        }
        final start = int.tryParse(parts[0].trim());
        final end = int.tryParse(parts[1].trim());
        if (start == null || end == null) {
          return PageRangeResult.invalid('Invalid range "$segment".');
        }
        if (start < 1 || end < 1) {
          return const PageRangeResult.invalid(
            'Page numbers must start at 1.',
          );
        }
        if (start > end) {
          return PageRangeResult.invalid(
            'Start page cannot exceed end page in "$segment".',
          );
        }
        if (end > totalPages) {
          return PageRangeResult.invalid(
            'Page $end exceeds document total ($totalPages).',
          );
        }
        for (var p = start; p <= end; p++) {
          final zeroBased = p - 1;
          if (seen.add(zeroBased)) {
            result.add(zeroBased);
          }
        }
      } else {
        final page = int.tryParse(segment);
        if (page == null) {
          return PageRangeResult.invalid('Invalid page number "$segment".');
        }
        if (page < 1) {
          return const PageRangeResult.invalid(
            'Page numbers must start at 1.',
          );
        }
        if (page > totalPages) {
          return PageRangeResult.invalid(
            'Page $page exceeds document total ($totalPages).',
          );
        }
        final zeroBased = page - 1;
        if (seen.add(zeroBased)) {
          result.add(zeroBased);
        }
      }
    }

    if (result.isEmpty) {
      return const PageRangeResult.invalid('Specify at least one page.');
    }

    return PageRangeResult.valid(List<int>.unmodifiable(result));
  }
}
