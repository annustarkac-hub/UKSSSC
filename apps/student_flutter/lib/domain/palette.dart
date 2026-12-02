/// CBT palette states (persisted on the server via responses + visits).
enum PaletteState { notVisited, visitedNotAnswered, answered, markedForReview, answeredAndMarked }

PaletteState paletteStateOf({required bool visited, required bool answered, required bool marked}) {
  if (answered && marked) return PaletteState.answeredAndMarked;
  if (marked) return PaletteState.markedForReview;
  if (answered) return PaletteState.answered;
  if (visited) return PaletteState.visitedNotAnswered;
  return PaletteState.notVisited;
}

class PaletteCounts {
  const PaletteCounts(this.answered, this.notAnswered, this.marked, this.notVisited);
  final int answered, notAnswered, marked, notVisited;

  factory PaletteCounts.of(Iterable<PaletteState> states) {
    var a = 0, na = 0, m = 0, nv = 0;
    for (final s in states) {
      switch (s) {
        case PaletteState.answered:
          a++;
        case PaletteState.answeredAndMarked:
          a++;
          m++;
        case PaletteState.markedForReview:
          m++;
          na++;
        case PaletteState.visitedNotAnswered:
          na++;
        case PaletteState.notVisited:
          nv++;
      }
    }
    return PaletteCounts(a, na, m, nv);
  }

  int get unanswered => notAnswered + notVisited;
}
