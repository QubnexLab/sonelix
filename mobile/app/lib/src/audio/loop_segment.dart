/// A segment belongs to a single source. A short minimum prevents seek storms.
class LoopSegment {
  Duration? start;
  Duration? end;

  bool canSetEnd(Duration position) =>
      start != null && position - start! >= const Duration(milliseconds: 500);

  void markStart(Duration position) {
    start = position;
    end = null;
  }

  void markEnd(Duration position) {
    if (canSetEnd(position)) end = position;
  }

  bool reachedEnd(Duration position) => end != null && position >= end!;

  void clear() {
    start = null;
    end = null;
  }
}
